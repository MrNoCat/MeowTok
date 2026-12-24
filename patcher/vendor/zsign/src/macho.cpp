// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#include "common.h"
#include "json.h"
#include "mach-o.h"
#include "openssl.h"
#include "signing.h"
#include "macho.h"

ZMachO::ZMachO()
{
	m_pBase = NULL;
	m_sSize = 0;
	m_bCSRealloced = false;
}

ZMachO::~ZMachO()
{
	CloseFile();
	FreeArchOes();
}

bool ZMachO::Init(const char* szFile)
{
	m_strFile = szFile;
	return OpenFile(szFile);
}

bool ZMachO::InitV(const char* szPath, ...)
{
	FORMAT_V(szPath, szFile);
	return Init(szFile);
}

bool ZMachO::Free()
{
	bool ret = CloseFile();
	FreeArchOes();
	return ret;
}

bool ZMachO::NewArchO(uint8_t* pBase, uint32_t uLength)
{
	ZArchO* archo = new ZArchO();
	if (archo->Init(pBase, uLength)) {
		m_arrArchOes.push_back(archo);
		return true;
	}
	delete archo;
	return false;
}

void ZMachO::FreeArchOes()
{
	for (size_t i = 0; i < m_arrArchOes.size(); i++) {
		ZArchO* archo = m_arrArchOes[i];
		delete archo;
	}
	m_pBase = NULL;
	m_sSize = 0;
	m_arrArchOes.clear();
}

bool ZMachO::OpenFile(const char* szPath)
{
	CloseFile();
	FreeArchOes();

	m_sSize = 0;
	m_pBase = (uint8_t*)ZFile::MapFile(szPath, 0, 0, &m_sSize, false);
	if (NULL != m_pBase) {
		if (m_sSize < sizeof(uint32_t) || m_sSize > UINT32_MAX) {
			ZLog::ErrorV(">>> Invalid mach-o file size (%zu)!\n", m_sSize);
			CloseFile();
			return false;
		}
		uint32_t magic = *((uint32_t*)m_pBase);
		if (FAT_CIGAM == magic || FAT_MAGIC == magic) {
			if (m_sSize < sizeof(fat_header)) {
				ZLog::ErrorV(">>> Truncated fat mach-o header!\n");
				CloseFile();
				return false;
			}
			fat_header* pFatHeader = (fat_header*)m_pBase;
			uint32_t nFatArch = (FAT_MAGIC == magic) ? pFatHeader->nfat_arch : LE(pFatHeader->nfat_arch);
			if (nFatArch == 0 || nFatArch > 64 || (size_t)nFatArch > (m_sSize - sizeof(fat_header)) / sizeof(fat_arch)) {
				ZLog::ErrorV(">>> Invalid fat_header nfat_arch (%u)!\n", nFatArch);
				CloseFile();
				return false;
			}
			for (uint32_t i = 0; i < nFatArch; i++) {
				fat_arch* pFatArch = (fat_arch*)(m_pBase + sizeof(fat_header) + sizeof(fat_arch) * i);
				uint32_t uOffset = (FAT_MAGIC == magic) ? pFatArch->offset : LE(pFatArch->offset);
				uint32_t uArchLength = (FAT_MAGIC == magic) ? pFatArch->size : LE(pFatArch->size);
				if ((uOffset % 4u) != 0 || (size_t)uOffset > m_sSize || (size_t)uArchLength > m_sSize - (size_t)uOffset || uArchLength < sizeof(mach_header)) {
					ZLog::ErrorV(">>> Fat mach-o arch slice out of bounds!\n");
					CloseFile();
					FreeArchOes();
					return false;
				}
				uint8_t* pArchBase = m_pBase + uOffset;
				if (!NewArchO(pArchBase, uArchLength)) {
					ZLog::ErrorV(">>> Invalid arch file in fat mach-o file!\n");
					CloseFile();
					FreeArchOes();
					return false;
				}
			}
		} else if (MH_MAGIC == magic || MH_CIGAM == magic || MH_MAGIC_64 == magic || MH_CIGAM_64 == magic) {
			if (!NewArchO(m_pBase, (uint32_t)m_sSize)) {
				ZLog::ErrorV(">>> Invalid mach-o file!\n");
				CloseFile();
				FreeArchOes();
				return false;
			}
		} else {
			ZLog::ErrorV(">>> Invalid mach-o file (magic: 0x%08x)!\n", magic);
			CloseFile();
			return false;
		}
	}

	return (!m_arrArchOes.empty());
}

bool ZMachO::CloseFile()
{
	if (NULL == m_pBase || m_sSize <= 0) {
		m_pBase = NULL;
		m_sSize = 0;
		return false;
	}

	uint8_t* pBase = m_pBase;
	size_t sSize = m_sSize;
	m_pBase = NULL;
	m_sSize = 0;

	if (!ZFile::UnmapFile((void*)pBase, sSize)) {
		ZLog::ErrorV(">>> CodeSign write(munmap) failed! Error: %p, %lu, %s\n", pBase, sSize, strerror(errno));
		return false;
	}
	return true;
}

void ZMachO::PrintInfo()
{
	for (size_t i = 0; i < m_arrArchOes.size(); i++) {
		ZArchO* archo = m_arrArchOes[i];
		archo->PrintInfo();
	}
}

bool ZMachO::CheckSignature() const
{
	return std::all_of(m_arrArchOes.cbegin(), m_arrArchOes.cend(), 
		[](ZArchO const * archo) {
			return archo->IsSigned();
		}
	);
}

bool ZMachO::Sign(ZSignAsset* pSignAsset, bool bForce, string strBundleId, string strInfoSHA1, string strInfoSHA256, const string& strCodeResourcesData)
{
	if (NULL == m_pBase || m_arrArchOes.empty()) {
		return false;
	}

	for (size_t i = 0; i < m_arrArchOes.size(); i++) {
		ZArchO* archo = m_arrArchOes[i];
		if (strBundleId.empty()) {
			jvalue jvInfo;
			jvInfo.read_plist(archo->m_strInfoPlist);
			strBundleId = jvInfo["CFBundleIdentifier"].as_cstr();
			if (strBundleId.empty()) {
				strBundleId = ZUtil::GetBaseName(m_strFile.c_str());
			}
		}

		if (strInfoSHA1.empty() || strInfoSHA256.empty()) {
			if (archo->m_strInfoPlist.empty()) {
				strInfoSHA1.append(20, 0);
				strInfoSHA256.append(32, 0);
			} else {
				ZSHA::SHA(archo->m_strInfoPlist, strInfoSHA1, strInfoSHA256);
			}
		}

		if (!archo->Sign(pSignAsset, bForce, strBundleId, strInfoSHA1, strInfoSHA256, strCodeResourcesData)) {
			if (!archo->m_bEnoughSpace && !m_bCSRealloced) {
				m_bCSRealloced = true;
				if (ReallocCodeSignSpace()) {
					return Sign(pSignAsset, bForce, strBundleId, strInfoSHA1, strInfoSHA256, strCodeResourcesData);
				}
			}
			return false;
		}
	}

	return CloseFile();
}

bool ZMachO::ReallocCodeSignSpace()
{
	ZLog::Warn(">>> Realloc CodeSignature space... \n");

	vector<uint32_t> arrMachOesSizes;
	for (size_t i = 0; i < m_arrArchOes.size(); i++) {
		string strNewArchOFile;
		ZUtil::StringFormatV(strNewArchOFile, "%s.archo.%zu", m_strFile.c_str(), i);
		uint32_t uNewLength = m_arrArchOes[i]->ReallocCodeSignSpace(strNewArchOFile);
		if (uNewLength <= 0) {
			for (size_t j = 0; j <= i; j++) {
				string tmp;
				ZUtil::StringFormatV(tmp, "%s.archo.%zu", m_strFile.c_str(), j);
				ZFile::RemoveFile(tmp.c_str());
			}
			ZLog::Error(">>> Failed!\n");
			return false;
		}
		arrMachOesSizes.push_back(uNewLength);
	}
	ZLog::Warn(">>> Success!\n");

	if (1 == m_arrArchOes.size()) {
		CloseFile();
		string strNewArchOFile = m_strFile + ".archo.0";
		if (0 == rename(strNewArchOFile.c_str(), m_strFile.c_str())) {
			return OpenFile(m_strFile.c_str());
		}
		ZFile::RemoveFile(strNewArchOFile.c_str());
	} else { //fat
		uint32_t uAlign = 16384;
		vector<fat_arch> arrArches;
		fat_header fath = *((fat_header*)m_pBase);
		int nFatArch = (FAT_MAGIC == fath.magic) ? fath.nfat_arch : LE(fath.nfat_arch);
		for (int i = 0; i < nFatArch; i++) {
			fat_arch arch = *((fat_arch*)(m_pBase + sizeof(fat_header) + sizeof(fat_arch) * i));
			arrArches.push_back(arch);
		}
		CloseFile();

		auto cleanupSlices = [&]() {
			for (size_t j = 0; j < arrMachOesSizes.size(); j++) {
				string tmp = m_strFile + ".archo." + std::to_string(j);
				ZFile::RemoveFile(tmp.c_str());
			}
		};

		if (arrArches.size() != m_arrArchOes.size()) {
			cleanupSlices();
			return false;
		}

		uint64_t uFatHeaderSize = sizeof(fat_header) + (uint64_t)arrArches.size() * sizeof(fat_arch);
		uint64_t uPadding1 = (uAlign - uFatHeaderSize % uAlign);
		uint64_t uOffset = uFatHeaderSize + uPadding1;
		for (size_t i = 0; i < arrArches.size(); i++) {
			fat_arch& arch = arrArches[i];
			uint32_t& uMachOSize = arrMachOesSizes[i];
			uint64_t uEnd = uOffset + (uint64_t)uMachOSize;
			uint64_t uPad = (uAlign - uEnd % uAlign);
			if (uOffset > UINT32_MAX || uEnd > UINT32_MAX || uEnd + uPad > UINT32_MAX) {
				cleanupSlices();
				return false;
			}

			arch.align = (FAT_MAGIC == fath.magic) ? 14 : BE((uint32_t)14);
			arch.offset = (FAT_MAGIC == fath.magic) ? (uint32_t)uOffset : BE((uint32_t)uOffset);
			arch.size = (FAT_MAGIC == fath.magic) ? uMachOSize : BE(uMachOSize);

			uOffset = uEnd + uPad;
		}

		string strNewFatMachOFile = m_strFile + ".fato";
		ZFile::RemoveFile(strNewFatMachOFile.c_str());

		string strFatHeader;
		strFatHeader.append((const char*)&fath, sizeof(fat_header));
		for (size_t i = 0; i < arrArches.size(); i++) {
			fat_arch& arch = arrArches[i];
			strFatHeader.append((const char*)&arch, sizeof(fat_arch));
		}

		string strPadding1;
		strPadding1.append((size_t)uPadding1, 0);

		if (!ZFile::AppendFile(strNewFatMachOFile.c_str(), strFatHeader) ||
			!ZFile::AppendFile(strNewFatMachOFile.c_str(), strPadding1)) {
			ZFile::RemoveFile(strNewFatMachOFile.c_str());
			cleanupSlices();
			return false;
		}

		for (size_t i = 0; i < arrArches.size(); i++) {
			size_t sSize = 0;
			string strNewArchOFile = m_strFile + ".archo." + std::to_string(i);
			uint8_t* pData = (uint8_t*)ZFile::MapFile(strNewArchOFile.c_str(), 0, 0, &sSize, true);
			if (NULL == pData) {
				ZFile::RemoveFile(strNewFatMachOFile.c_str());
				cleanupSlices();
				return false;
			}
			string strPadding;
			strPadding.append((uAlign - sSize % uAlign), 0);

			bool okW = ZFile::AppendFile(strNewFatMachOFile.c_str(), (const char*)pData, sSize) &&
					   ZFile::AppendFile(strNewFatMachOFile.c_str(), strPadding);

			ZFile::UnmapFile((void*)pData, sSize);
			ZFile::RemoveFile(strNewArchOFile.c_str());
			if (!okW) {
				ZFile::RemoveFile(strNewFatMachOFile.c_str());
				cleanupSlices();
				return false;
			}
		}

		if (0 == rename(strNewFatMachOFile.c_str(), m_strFile.c_str())) {
			return OpenFile(m_strFile.c_str());
		}
		ZFile::RemoveFile(strNewFatMachOFile.c_str());
	}

	return false;
}

bool ZMachO::InjectDylib(bool bWeakInject, const char* szDylibFile)
{
	ZLog::WarnV(">>> InjectDylib: %s %s... \n", szDylibFile, bWeakInject ? "(weak)" : "");

	vector<uint32_t> arrMachOesSizes;
	for (size_t i = 0; i < m_arrArchOes.size(); i++) {
		if (!m_arrArchOes[i]->InjectDylib(bWeakInject, szDylibFile)) {
			ZLog::Error(">>> Failed!\n");
			return false;
		}
	}
	ZLog::Warn(">>> Success!\n");
	return true;
}

bool ZMachO::EnsureRPath(const char* szRPath)
{
	for (size_t i = 0; i < m_arrArchOes.size(); i++) {
		if (!m_arrArchOes[i]->EnsureRPath(szRPath)) {
			return false;
		}
	}
	return true;
}

void ZMachO::RemoveDylibs(const set<string>& setDylibs)
{
	for (size_t i = 0; i < m_arrArchOes.size(); i++) {
		m_arrArchOes[i]->RemoveDylibs(setDylibs);
	}
}
