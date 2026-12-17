// MeowTok — C++ ZSign Security, Sanitizer (ASan/UBSan/LSan) & Fuzzing Harness
// Exercises: macho.cpp, archo.cpp, signing.cpp, archive.cpp, fs.cpp, sha.cpp, openssl.cpp, certcheck.cpp
#include "common.h"
#include "archive.h"
#include "macho.h"
#include "archo.h"
#include "openssl.h"
#include "certcheck.h"
#include "third-party/minizip/zip.h"

#include <openssl/cms.h>
#include <openssl/err.h>
#include <openssl/evp.h>
#include <openssl/pkcs12.h>
#include <openssl/pem.h>
#include <openssl/x509.h>
#include <openssl/x509v3.h>
#include <openssl/rsa.h>

#include <cassert>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <string>
#include <vector>
#include <unistd.h>

static void require(bool cond, const char* msg) {
	if (!cond) {
		fprintf(stderr, "[FAIL] %s\n", msg);
		exit(1);
	}
}

static uint32_t swap32(uint32_t v) {
	return ((v & 0x000000FFu) << 24) |
	       ((v & 0x0000FF00u) << 8)  |
	       ((v & 0x00FF0000u) >> 8)  |
	       ((v & 0xFF000000u) >> 24);
}

// Build a minimal valid 64-bit arm64 Mach-O with __TEXT and __LINKEDIT segments.
static vector<uint8_t> make_valid_macho64() {
	vector<uint8_t> buf(0x4000, 0);

	mach_header_64 hdr = {};
	hdr.magic = MH_MAGIC_64;
	hdr.cputype = CPU_TYPE_ARM64;
	hdr.cpusubtype = 0;
	hdr.filetype = MH_EXECUTE;
	hdr.ncmds = 2;

	segment_command_64 textSeg = {};
	textSeg.cmd = LC_SEGMENT_64;
	textSeg.cmdsize = sizeof(segment_command_64) + sizeof(section_64);
	memcpy(textSeg.segname, "__TEXT", 6);
	textSeg.vmaddr = 0x100000000ULL;
	textSeg.vmsize = 0x2000;
	textSeg.fileoff = 0;
	textSeg.filesize = 0x2000;
	textSeg.maxprot = 7;
	textSeg.initprot = 5;
	textSeg.nsects = 1;

	section_64 textSec = {};
	memcpy(textSec.sectname, "__text", 6);
	memcpy(textSec.segname, "__TEXT", 6);
	textSec.addr = 0x100001000ULL;
	textSec.size = 0x100;
	textSec.offset = 0x1000;
	textSec.align = 2;

	segment_command_64 linkSeg = {};
	linkSeg.cmd = LC_SEGMENT_64;
	linkSeg.cmdsize = sizeof(segment_command_64);
	memcpy(linkSeg.segname, "__LINKEDIT", 10);
	linkSeg.vmaddr = 0x100002000ULL;
	linkSeg.vmsize = 0x2000;
	linkSeg.fileoff = 0x2000;
	linkSeg.filesize = 0x2000;
	linkSeg.maxprot = 7;
	linkSeg.initprot = 1;
	linkSeg.nsects = 0;

	hdr.sizeofcmds = textSeg.cmdsize + linkSeg.cmdsize;

	size_t pos = 0;
	memcpy(buf.data() + pos, &hdr, sizeof(hdr)); pos += sizeof(hdr);
	memcpy(buf.data() + pos, &textSeg, sizeof(textSeg)); pos += sizeof(textSeg);
	memcpy(buf.data() + pos, &textSec, sizeof(textSec)); pos += sizeof(textSec);
	memcpy(buf.data() + pos, &linkSeg, sizeof(linkSeg)); pos += sizeof(linkSeg);
	return buf;
}

static vector<uint8_t> make_fat_macho(const vector<uint8_t>& arm64Slice) {
	const uint32_t sliceOff = 0x1000;
	vector<uint8_t> buf(sliceOff + arm64Slice.size(), 0);
	fat_header fh = {};
	fh.magic = swap32(FAT_MAGIC);
	fh.nfat_arch = swap32(1);
	fat_arch fa = {};
	fa.cputype = (cpu_type_t)swap32((uint32_t)CPU_TYPE_ARM64);
	fa.cpusubtype = 0;
	fa.offset = swap32(sliceOff);
	fa.size = swap32((uint32_t)arm64Slice.size());
	fa.align = swap32(12);
	memcpy(buf.data(), &fh, sizeof(fh));
	memcpy(buf.data() + sizeof(fh), &fa, sizeof(fa));
	memcpy(buf.data() + sliceOff, arm64Slice.data(), arm64Slice.size());
	return buf;
}

static bool write_zip_single_entry(const string& zipPath, const string& entryName,
                                   const uint8_t* data, size_t len, uint32_t extAttr = 0) {
	zipFile zf = zipOpen64(zipPath.c_str(), APPEND_STATUS_CREATE);
	if (!zf) return false;
	zip_fileinfo zi = {};
	zi.external_fa = extAttr;
	if (zipOpenNewFileInZip64(zf, entryName.c_str(), &zi, NULL, 0, NULL, 0, NULL,
	                          Z_DEFLATED, Z_DEFAULT_COMPRESSION, 0) != ZIP_OK) {
		zipClose(zf, NULL);
		return false;
	}
	if (len > 0 && zipWriteInFileInZip(zf, data, (unsigned int)len) < 0) {
		zipCloseFileInZip(zf);
		zipClose(zf, NULL);
		return false;
	}
	zipCloseFileInZip(zf);
	zipClose(zf, NULL);
	return true;
}

static void test_macho_and_archo(const string& tmpDir) {
	vector<uint8_t> valid = make_valid_macho64();
	string validPath = tmpDir + "/valid_macho";
	require(ZFile::WriteFile(validPath.c_str(), (const char*)valid.data(), valid.size()), "write valid macho");

	// 1. Valid thin Mach-O init, repeated init/free (double-munmap regression test)
	{
		ZMachO mo;
		require(mo.Init(validPath.c_str()), "ZMachO::Init valid thin");
		require(mo.InjectDylib(true, "@rpath/MeowTok.dylib"), "ZMachO::InjectDylib");
		set<string> rm = { "@rpath/MeowTok.dylib" };
		mo.RemoveDylibs(rm);
		// Re-init on same ZMachO instance without explicit Free() -> must not double-munmap!
		require(mo.Init(validPath.c_str()), "ZMachO::Init second time without Free");
		require(mo.Free(), "ZMachO::Free");
		require(!mo.Free(), "ZMachO::Free second call returns false (no double-munmap)");
	}

	// 2. Valid FAT Mach-O + re-init on corrupt file (error path CloseFile safety)
	{
		vector<uint8_t> fat = make_fat_macho(valid);
		string fatPath = tmpDir + "/valid_fat";
		require(ZFile::WriteFile(fatPath.c_str(), (const char*)fat.data(), fat.size()), "write valid fat");
		string badPath = tmpDir + "/bad_macho";
		string junk = "NOT_A_MACHO_HEADER_0123456789";
		require(ZFile::WriteFile(badPath.c_str(), junk), "write bad macho");

		ZMachO mo;
		require(mo.Init(fatPath.c_str()), "ZMachO::Init valid fat");
		require(!mo.Init(badPath.c_str()), "ZMachO::Init bad after fat must fail cleanly");
		require(!mo.Free(), "ZMachO::Free after failed re-init already unmapped");
	}

	// 3. Malformed FAT headers (nfat = 0, 65, 0xFFFFFFFF, OOB slice)
	{
		const uint32_t badCounts[] = { 0u, 65u, 0xFFFFFFFFu };
		for (uint32_t c : badCounts) {
			vector<uint8_t> b(128, 0);
			fat_header fh = { swap32(FAT_MAGIC), swap32(c) };
			memcpy(b.data(), &fh, sizeof(fh));
			string p = tmpDir + "/bad_fat_" + to_string(c);
			require(ZFile::WriteFile(p.c_str(), (const char*)b.data(), b.size()), "write bad fat");
			ZMachO mo;
			require(!mo.Init(p.c_str()), "bad nfat_arch must be rejected");
		}
		// OOB slice offset/size
		vector<uint8_t> b(128, 0);
		fat_header fh = { swap32(FAT_MAGIC), swap32(1) };
		fat_arch fa = {};
		fa.cputype = (cpu_type_t)swap32((uint32_t)CPU_TYPE_ARM64);
		fa.offset = swap32(0x10000);
		fa.size = swap32(0x20000);
		memcpy(b.data(), &fh, sizeof(fh));
		memcpy(b.data() + sizeof(fh), &fa, sizeof(fa));
		string p = tmpDir + "/oob_fat";
		require(ZFile::WriteFile(p.c_str(), (const char*)b.data(), b.size()), "write oob fat");
		ZMachO mo;
		require(!mo.Init(p.c_str()), "OOB FAT slice must be rejected");
	}

	// 4. Malformed Mach-O load commands (cmdsize=0, cmdsize=4, sizeofcmds overflow, nsects overflow)
	{
		// cmdsize = 0 (infinite loop guard)
		vector<uint8_t> m1 = valid;
		uint32_t zero = 0;
		memcpy(m1.data() + sizeof(mach_header_64) + 4, &zero, 4);
		ZArchO a1;
		require(!a1.Init(m1.data(), (uint32_t)m1.size()), "cmdsize=0 rejected");

		// sizeofcmds > buffer size
		vector<uint8_t> m2 = valid;
		uint32_t huge = 0x7FFFFFFFu;
		memcpy(m2.data() + 20, &huge, 4);
		ZArchO a2;
		require(!a2.Init(m2.data(), (uint32_t)m2.size()), "sizeofcmds overflow rejected");

		// nsects overflow in LC_SEGMENT_64
		vector<uint8_t> m3 = valid;
		segment_command_64* seg = (segment_command_64*)(m3.data() + sizeof(mach_header_64));
		seg->nsects = 0xFFFFFFFFu;
		ZArchO a3;
		require(!a3.Init(m3.data(), (uint32_t)m3.size()), "nsects overflow rejected");
	}

	// 5. Ad-hoc signing round-trip on valid Mach-O (tests signing.cpp + ReallocCodeSignSpace + ZArchO::Sign)
	{
		string signPath = tmpDir + "/sign_macho";
		require(ZFile::WriteFile(signPath.c_str(), (const char*)valid.data(), valid.size()), "write sign macho");
		ZSignAsset asset;
		require(asset.Init("", "", "", "", "", true, false, true), "ZSignAsset adhoc Init");
		ZMachO mo;
		require(mo.Init(signPath.c_str()), "ZMachO::Init for adhoc Sign");
		require(mo.Sign(&asset, true, "com.meowtok.test", "", "", ""), "ZMachO::Sign adhoc");
		mo.Free();
	}

	// 6. Deterministic Mach-O fuzzing (1000 in-memory ZArchO::Init + 150 mmap ZMachO::Init)
	std::mt19937 rng(20261217u);
	vector<uint8_t> fatSeed = make_fat_macho(valid);
	for (int i = 0; i < 1000; i++) {
		vector<uint8_t> sample;
		if (i % 3 == 0) {
			size_t sz = rng() % 512;
			sample.resize(sz);
			for (size_t j = 0; j < sz; j++) sample[j] = (uint8_t)(rng() & 0xFF);
		} else {
			sample = (i % 2 == 0) ? valid : fatSeed;
			if (i % 5 == 0 && !sample.empty()) sample.resize(rng() % sample.size());
			int flips = 1 + (int)(rng() % 16);
			for (int k = 0; k < flips && !sample.empty(); k++) {
				sample[rng() % sample.size()] = (uint8_t)(rng() & 0xFF);
			}
		}
		ZArchO ao;
		if (!sample.empty()) {
			if (ao.Init(sample.data(), (uint32_t)sample.size())) {
				(void)ao.IsSigned();
				(void)ao.IsExecute();
			}
		}
		if (i < 150) {
			string fp = tmpDir + "/fuzz_mo.bin";
			ZFile::WriteFile(fp.c_str(), (const char*)sample.data(), sample.size());
			ZMachO mo;
			if (mo.Init(fp.c_str())) {
				(void)mo.CheckSignature();
			}
			mo.Free();
		}
	}
	printf("[PASS] C++ macho.cpp / archo.cpp / signing.cpp (bounds + double-unmap + 1150 fuzz cases)\n");
}

static void test_archive_fs_sha(const string& tmpDir) {
	// 1. Valid Archive + Extract round-trip
	string srcDir = tmpDir + "/zip_src";
	string outDir = tmpDir + "/zip_out";
	string okZip = tmpDir + "/ok.zip";
	require(ZFile::CreateFolder(srcDir.c_str()), "create zip_src");
	require(ZFile::WriteFile((srcDir + "/hello.txt").c_str(), "MeowTok Phase 3"), "write hello.txt");
	require(Zip::Archive(srcDir, okZip, 6), "Zip::Archive valid");
	require(ZFile::CreateFolder(outDir.c_str()), "create zip_out");
	require(Zip::Extract(okZip.c_str(), outDir.c_str()), "Zip::Extract valid");
	string readBack;
	require(ZFile::ReadFile((outDir + "/hello.txt").c_str(), readBack) && readBack == "MeowTok Phase 3", "extracted content matches");

	// 2. Zip Slip attacks (must fail closed and never write outside target)
	const char* slipNames[] = {
		"../evil_slip.txt",
		"sub/../../evil_slip.txt",
		"/etc/evil_slip.txt",
		"sub\\..\\evil_slip.txt",
	};
	const uint8_t payload[] = "PWNED";
	for (int i = 0; i < 4; i++) {
		string zp = tmpDir + "/slip_" + to_string(i) + ".zip";
		string dst = tmpDir + "/slip_out_" + to_string(i);
		ZFile::CreateFolder(dst.c_str());
		require(write_zip_single_entry(zp, slipNames[i], payload, sizeof(payload) - 1), "write slip zip");
		require(!Zip::Extract(zp.c_str(), dst.c_str()), "Zip Slip must be rejected");
		require(!ZFile::IsFileExists((tmpDir + "/evil_slip.txt").c_str()), "Zip Slip wrote outside root");
	}

	// 3. Symlink entry inside ZIP must be refused
	{
		string zp = tmpDir + "/symlink.zip";
		string dst = tmpDir + "/symlink_out";
		ZFile::CreateFolder(dst.c_str());
		require(write_zip_single_entry(zp, "link_to_etc", (const uint8_t*)"/etc/passwd", 11, (0120777u << 16)), "write symlink zip");
		require(!Zip::Extract(zp.c_str(), dst.c_str()), "ZIP symlink must be rejected");
	}

	// 4. Corrupted ZIP + CRC-32 bit-flip rejection
	{
		string corrupt = tmpDir + "/corrupt.zip";
		require(ZFile::WriteFile(corrupt.c_str(), "PK\x03\x04truncated_corrupt_archive"), "write corrupt zip");
		string dst = tmpDir + "/corrupt_out";
		ZFile::CreateFolder(dst.c_str());
		require(!Zip::Extract(corrupt.c_str(), dst.c_str()), "corrupt ZIP must be rejected");

		// Tamper with compressed payload byte in a valid zip to trigger CRC-32 mismatch
		string bigTxt(1024, '\0');
		for (size_t k = 0; k < bigTxt.size(); k++) bigTxt[k] = (char)((k * 73 + 19) & 0xFF);
		string crcZip = tmpDir + "/crc_bad.zip";
		require(write_zip_single_entry(crcZip, "data.txt", (const uint8_t*)bigTxt.data(), bigTxt.size()), "write crc zip");
		string rawZip;
		require(ZFile::ReadFile(crcZip.c_str(), rawZip) && rawZip.size() > 80, "read crc zip");
		rawZip[14] ^= 0xFF; // corrupt local file header CRC-32
		rawZip[60] ^= 0xFF; // corrupt compressed stream byte
		require(ZFile::WriteFile(crcZip.c_str(), rawZip), "overwrite tampered crc zip");
		string crcDst = tmpDir + "/crc_out";
		ZFile::CreateFolder(crcDst.c_str());
		require(!Zip::Extract(crcZip.c_str(), crcDst.c_str()), "CRC-32 tampered ZIP must be rejected");
	}

	// 5. Zip Bomb (20 MiB zeros -> >100:1 ratio) must be rejected
	{
		vector<uint8_t> zeros(20u * 1024u * 1024u, 0);
		string bombZip = tmpDir + "/bomb.zip";
		require(write_zip_single_entry(bombZip, "zeros.bin", zeros.data(), zeros.size()), "write bomb zip");
		string bombDst = tmpDir + "/bomb_out";
		ZFile::CreateFolder(bombDst.c_str());
		require(!Zip::Extract(bombZip.c_str(), bombDst.c_str()), "Zip Bomb ratio >100:1 must be rejected");
	}

	// 6. fs.cpp: MapFile non-regular, CopyFile O_NOFOLLOW symlink, RemoveFolder return value
	{
		size_t mappedSz = 0;
		require(ZFile::MapFile(srcDir.c_str(), 0, 0, &mappedSz, true) == NULL, "MapFile on directory must fail");
		string symPath = tmpDir + "/fs_symlink";
		require(symlink((srcDir + "/hello.txt").c_str(), symPath.c_str()) == 0, "create test symlink");
		require(!ZFile::CopyFile(symPath.c_str(), (tmpDir + "/copied_from_sym").c_str()), "CopyFile must refuse symlink (O_NOFOLLOW)");
		string rmDir = tmpDir + "/to_remove";
		require(ZFile::CreateFolder(rmDir.c_str()), "create to_remove");
		require(ZFile::RemoveFolder(rmDir.c_str()), "RemoveFolder returns true on success");
		require(!ZFile::IsFolder(rmDir.c_str()), "RemoveFolder deleted target folder");
	}

	// 7. sha.cpp: streaming SHAFile matches in-memory SHA across multiple 64 KiB chunks
	{
		string data(262144 + 137, '\0');
		for (size_t i = 0; i < data.size(); i++) data[i] = (char)((i * 131 + 17) & 0xFF);
		string shaPath = tmpDir + "/sha_test.bin";
		require(ZFile::WriteFile(shaPath.c_str(), data), "write sha_test.bin");
		string mem1, mem256, file1, file256;
		require(ZSHA::SHA(data, mem1, mem256), "ZSHA::SHA");
		require(ZSHA::SHAFile(shaPath.c_str(), file1, file256), "ZSHA::SHAFile");
		require(mem1 == file1 && mem256 == file256, "streaming SHAFile must match in-memory SHA");
	}

	printf("[PASS] C++ archive.cpp / fs.cpp / sha.cpp (Zip Slip, symlink, CRC-32, Zip Bomb, O_NOFOLLOW, streaming SHA)\n");
}

static void test_openssl_and_certcheck(const string& tmpDir) {
	// 1. Corrupted / garbage inputs to ZSignAsset::Init, GetCMSContent, GetCMSInfo (LSan leak check)
	{
		string junkPath = tmpDir + "/junk.p12";
		require(ZFile::WriteFile(junkPath.c_str(), "not-a-pkcs12-or-pem-blob-1234567890"), "write junk.p12");
		ZSignAsset asset;
		require(!asset.Init(junkPath, "", junkPath, "", "wrongpw", false, false, false), "corrupt p12 Init must fail cleanly");

		std::mt19937 rng(987654u);
		for (int i = 0; i < 200; i++) {
			string blob(rng() % 256, '\0');
			for (char& c : blob) c = (char)(rng() & 0xFF);
			string out;
			(void)ZSignAsset::GetCMSContent(blob, out);
			jvalue jv;
			if (!blob.empty()) {
				(void)ZSignAsset::GetCMSInfo((uint8_t*)blob.data(), (uint32_t)blob.size(), jv);
			}
		}
	}

	// 2. Ephemeral v3 CA + Leaf cert & P12 generated in-memory via OpenSSL -> GenerateCMS leak test!
	{
		auto addExt = [](X509* cert, X509* issuer, int nid, const char* val) {
			X509V3_CTX ctx;
			X509V3_set_ctx_nodb(&ctx);
			X509V3_set_ctx(&ctx, issuer, cert, NULL, NULL, 0);
			X509_EXTENSION* ex = X509V3_EXT_conf_nid(NULL, &ctx, nid, val);
			require(ex != NULL, "X509V3_EXT_conf_nid");
			require(X509_add_ext(cert, ex, -1) == 1, "X509_add_ext");
			X509_EXTENSION_free(ex);
		};

		EVP_PKEY* caKey = EVP_RSA_gen(2048);
		require(caKey != NULL, "EVP_RSA_gen caKey");
		X509* caCert = X509_new();
		require(caCert != NULL, "X509_new caCert");
		X509_set_version(caCert, 2);
		ASN1_INTEGER_set(X509_get_serialNumber(caCert), 1);
		X509_gmtime_adj(X509_get_notBefore(caCert), -60);
		X509_gmtime_adj(X509_get_notAfter(caCert), 3600);
		X509_set_pubkey(caCert, caKey);
		X509_NAME* caName = X509_get_subject_name(caCert);
		X509_NAME_add_entry_by_txt(caName, "CN", MBSTRING_ASC, (const unsigned char*)"MeowTok Ephemeral CA", -1, -1, 0);
		X509_set_issuer_name(caCert, caName);
		addExt(caCert, caCert, NID_basic_constraints, "critical,CA:TRUE");
		addExt(caCert, caCert, NID_key_usage, "critical,keyCertSign,cRLSign");
		require(X509_sign(caCert, caKey, EVP_sha256()) > 0, "X509_sign caCert");

		EVP_PKEY* leafKey = EVP_RSA_gen(2048);
		require(leafKey != NULL, "EVP_RSA_gen leafKey");
		X509* leafCert = X509_new();
		require(leafCert != NULL, "X509_new leafCert");
		X509_set_version(leafCert, 2);
		ASN1_INTEGER_set(X509_get_serialNumber(leafCert), 2);
		X509_gmtime_adj(X509_get_notBefore(leafCert), -60);
		X509_gmtime_adj(X509_get_notAfter(leafCert), 3600);
		X509_set_pubkey(leafCert, leafKey);
		X509_NAME* leafName = X509_get_subject_name(leafCert);
		X509_NAME_add_entry_by_txt(leafName, "CN", MBSTRING_ASC, (const unsigned char*)"MeowTok Ephemeral Leaf", -1, -1, 0);
		X509_set_issuer_name(leafCert, caName);
		addExt(leafCert, caCert, NID_basic_constraints, "critical,CA:FALSE");
		addExt(leafCert, caCert, NID_key_usage, "critical,digitalSignature");
		require(X509_sign(leafCert, caKey, EVP_sha256()) > 0, "X509_sign leafCert");

		// Include CA cert in PKCS12 chain so ZSignAsset::GenerateCMS finds leaf's issuer in m_caCerts
		STACK_OF(X509)* caStack = sk_X509_new_null();
		require(caStack != NULL && sk_X509_push(caStack, caCert) > 0, "build ephemeral CA stack");
		PKCS12* p12 = PKCS12_create("ephemeral-test-only", "test", leafKey, leafCert, caStack, 0, 0, 0, 0, 0);
		sk_X509_free(caStack);
		require(p12 != NULL, "PKCS12_create");
		string p12Path = tmpDir + "/ephemeral.p12";
		FILE* fp = fopen(p12Path.c_str(), "wb");
		require(fp != NULL, "open ephemeral.p12");
		require(i2d_PKCS12_fp(fp, p12) == 1, "write ephemeral.p12");
		fclose(fp);
		// Also generate a CMS-signed ephemeral .mobileprovision so ZSignAsset::Init exercises full PKCS12 + CMS flow
		string provPlist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
		                   "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">"
		                   "<plist version=\"1.0\"><dict>"
		                   "<key>TeamIdentifier</key><array><string>TESTTEAM01</string></array>"
		                   "<key>Entitlements</key><dict><key>application-identifier</key><string>TESTTEAM01.com.meowtok.test</string></dict>"
		                   "</dict></plist>";
		BIO* inBio = BIO_new_mem_buf(provPlist.data(), (int)provPlist.size());
		require(inBio != NULL, "BIO_new_mem_buf provPlist");
		CMS_ContentInfo* provCms = CMS_sign(leafCert, leafKey, NULL, inBio, CMS_BINARY);
		BIO_free(inBio);
		require(provCms != NULL, "CMS_sign ephemeral mobileprovision");
		string provPath = tmpDir + "/ephemeral.mobileprovision";
		BIO* outBio = BIO_new_file(provPath.c_str(), "wb");
		require(outBio != NULL && i2d_CMS_bio(outBio, provCms) == 1, "write ephemeral.mobileprovision");
		BIO_free(outBio);
		CMS_ContentInfo_free(provCms);

		PKCS12_free(p12);
		X509_free(leafCert);
		EVP_PKEY_free(leafKey);
		X509_free(caCert);
		EVP_PKEY_free(caKey);

		ZSignAsset asset;
		require(asset.Init("", p12Path, provPath, "", "ephemeral-test-only", false, false, true), "ZSignAsset::Init ephemeral P12");
		string cmsOut;
		string dummyCD(32, 'A');
		string dummyPlist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict/></plist>";
		string h1(20, '\x11'), h256(32, '\x22');
		if (!asset.GenerateCMS(dummyCD, dummyPlist, h1, h256, cmsOut) || cmsOut.empty()) {
			ERR_print_errors_fp(stderr);
			require(false, "ZSignAsset::GenerateCMS");
		}
		jvalue cmsInfo;
		require(ZSignAsset::GetCMSInfo((uint8_t*)cmsOut.data(), (uint32_t)cmsOut.size(), cmsInfo), "ZSignAsset::GetCMSInfo valid CMS");
	}

	// 3. certcheck.cpp: corrupted files + malicious CFBundleExecutable path traversal
	{
		require(CheckCertificate(tmpDir + "/nonexistent.ipa", "") < 0, "CheckCertificate missing file");
		require(CheckCertificate(tmpDir + "/junk.p12", "pw") < 0, "CheckCertificate corrupt p12");

		string evilApp = tmpDir + "/Evil.app";
		require(ZFile::CreateFolder(evilApp.c_str()), "create Evil.app");
		string badPlist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
		                  "<plist version=\"1.0\"><dict>"
		                  "<key>CFBundleExecutable</key><string>../../etc/passwd</string>"
		                  "</dict></plist>";
		require(ZFile::WriteFile((evilApp + "/Info.plist").c_str(), badPlist), "write Evil.app/Info.plist");
		require(CheckSignedBinary(evilApp) < 0, "CheckSignedBinary must reject path traversal CFBundleExecutable");
	}

	printf("[PASS] C++ openssl.cpp / certcheck.cpp (CMS leak check, 200 ASN.1 fuzz cases, CheckSignedBinary traversal)\n");
}

int main() {
	ZLog::SetLogLever(ZLog::E_NONE);

	char tmpl[] = "/tmp/meowtok_zsign_asan_XXXXXX";
	char* dir = mkdtemp(tmpl);
	require(dir != NULL, "mkdtemp");
	string tmpDir(dir);

	test_macho_and_archo(tmpDir);
	test_archive_fs_sha(tmpDir);
	test_openssl_and_certcheck(tmpDir);

	ZFile::RemoveFolder(tmpDir.c_str());
	printf("ALL C++ ZSIGN ASAN/UBSAN/FUZZ TESTS PASSED!\n");
	return 0;
}
