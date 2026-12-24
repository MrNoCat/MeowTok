// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#include "archive.h"

#if defined(ZSIGN_SYSTEM_MINIZIP_NG)
#include <zip.h>
#include <unzip.h>
#elif defined(ZSIGN_SYSTEM_MINIZIP)
#include <minizip/zip.h>
#include <minizip/unzip.h>
#else
#include "third-party/minizip/zip.h"
#include "third-party/minizip/unzip.h"
#endif

void Zip::GetModificationTime(const char* path, void* zfi)
{
	zip_fileinfo* zi = (zip_fileinfo*)zfi;
	struct stat st = { 0 };
	memset(zi, 0, sizeof(zip_fileinfo));
	if (0 == stat(path, &st)) {
#ifdef _WIN32
		struct tm tm = { 0 };
		localtime_s(&tm, &st.st_mtime);
		zi->tmz_date.tm_sec = tm.tm_sec;
		zi->tmz_date.tm_min = tm.tm_min;
		zi->tmz_date.tm_hour = tm.tm_hour;
		zi->tmz_date.tm_mday = tm.tm_mday;
		zi->tmz_date.tm_mon = tm.tm_mon;
		zi->tmz_date.tm_year = tm.tm_year + 1900;
#else
		struct tm tm = { 0 };
		localtime_r(&st.st_mtime, &tm);
		zi->tmz_date.tm_sec = tm.tm_sec;
		zi->tmz_date.tm_min = tm.tm_min;
		zi->tmz_date.tm_hour = tm.tm_hour;
		zi->tmz_date.tm_mday = tm.tm_mday;
		zi->tmz_date.tm_mon = tm.tm_mon;
		zi->tmz_date.tm_year = tm.tm_year + 1900;
#endif
	}
}

bool Zip::_WriteFileToZip(void* hZip, const string& strFile, const string& strRelativePath, int zip_level)
{
	FILE* fp = NULL;
	_fopen64(fp, strFile.c_str(), "rb");
	if (NULL == fp) {
		ZLog::ErrorV(">>> Zip: Failed to open file: %s\n", strFile.c_str());
		return false;
	}

	zip_fileinfo zi = { 0 };
	GetModificationTime(strFile.c_str(), &zi);
	if (ZIP_OK != zipOpenNewFileInZip3_64(hZip, strRelativePath.c_str(), &zi, NULL, 0, NULL, 0, NULL, Z_DEFLATED, zip_level, 0, -MAX_WBITS, DEF_MEM_LEVEL, 0, NULL, 0, 0)) {
		fclose(fp);
		ZLog::ErrorV(">>> Zip: Failed to add file to zip: %s\n", strRelativePath.c_str());
		return false;
	}

	bool bRet = true;
	char buffer[4096];
	size_t bytes_read = fread(buffer, 1, sizeof(buffer), fp);
	while (bytes_read > 0) {
		if (zipWriteInFileInZip(hZip, buffer, (uint32_t)bytes_read) < 0) {
			bRet = false;
			break;
		}
		bytes_read = fread(buffer, 1, sizeof(buffer), fp);
	}
	if (ferror(fp)) {
		bRet = false;
	}

	if (ZIP_OK != zipCloseFileInZip(hZip)) {
		bRet = false;
	}
	fclose(fp);
	return bRet;
}

bool Zip::_CreateFolderToZip(void* hZip, const string& strFolder, const string& strRelativePath, int zip_level)
{
	zip_fileinfo zi = { 0 };
	GetModificationTime(strFolder.c_str(), &zi);
	if (ZIP_OK != zipOpenNewFileInZip3_64(hZip, strRelativePath.c_str(), &zi, NULL, 0, NULL, 0, NULL, Z_DEFLATED, zip_level, 0, -MAX_WBITS, DEF_MEM_LEVEL, 0, NULL, 0, 0)) {
		ZLog::ErrorV(">>> Zip: Failed to create folder to zip: %s\n", strRelativePath.c_str());
		return false;
	}
	zipCloseFileInZip(hZip);
	return true;
}

bool Zip::Archive(const string& strFolder, const string& strZipFile, int nZipLevel)
{
	 if (nZipLevel < 0 || nZipLevel > 9) {
		ZLog::ErrorV(">>> Zip: Invalid compression level: %d\n", nZipLevel);
        return false;
    }
    
    zipFile zf = zipOpen64(strZipFile.c_str(), 0);
    if (!zf) {
		ZLog::ErrorV(">>> Zip: Failed to create zip file: %s\n", strZipFile.c_str());
        return false;
    }

	bool bRet = true;
	ZFile::EnumFolder(strFolder.c_str(), true, NULL, [&](bool bFolder, const string& strPath) {
		string strRelativePath = strPath.substr(strFolder.size() + 1);
		ZUtil::StringReplace(strRelativePath, "\\", "/");

#ifdef _WIN32
		iconv ic;
		strRelativePath = ic.A2U8(strRelativePath);
#endif

		if (bFolder) {
			strRelativePath += "/";
			if (!_CreateFolderToZip(zf, strPath, strRelativePath, nZipLevel)) {
				bRet = false;
				return true;
			}
		} else {
			if (!_WriteFileToZip(zf, strPath, strRelativePath, nZipLevel)) {
				bRet = false;
				return true;
			}
		}
		return false;
	});

    zipClose(zf, NULL);
	return bRet;
}

bool Zip::_EnumZipItems(const char* zip_file, enum_zip_items_callback callback)
{
	unzFile uf = unzOpen64(zip_file);
	if (NULL == uf) {
		return false;
	}

	unz_global_info64 gi;
	if (UNZ_OK != unzGetGlobalInfo64(uf, &gi)) {
		unzClose(uf);
		return false;
	}

	static const uint64_t kMaxZipEntries = 65536ULL;
	if (gi.number_entry > kMaxZipEntries) {
		ZLog::ErrorV(">>> Zip: too many entries (%llu)\n", (unsigned long long)gi.number_entry);
		unzClose(uf);
		return false;
	}

	bool bRet = true;
	unz_file_info64 fi = { 0 };
	char szPath[PATH_MAX] = { 0 };
	for (uint64_t i = 0; i < gi.number_entry; i++) {
		memset(szPath, 0, sizeof(szPath));
		if (UNZ_OK != unzGetCurrentFileInfo64(uf, &fi, szPath, sizeof(szPath) - 1, NULL, 0, NULL, 0)) {
			bRet = false;
			break;
		}
		szPath[sizeof(szPath) - 1] = '\0';
		if (fi.size_filename == 0 || fi.size_filename >= sizeof(szPath) || strlen(szPath) != (size_t)fi.size_filename) {
			ZLog::Error(">>> Zip: rejected truncated or NUL-containing filename\n");
			bRet = false;
			break;
		}

		// Reject symlink entries (Unix S_IFLNK = 0120000 in upper 16 bits of external_fa).
		uint32_t unixMode = (uint32_t)(fi.external_fa >> 16);
		if ((unixMode & 0170000u) == 0120000u) {
			ZLog::ErrorV(">>> Zip: rejected symlink entry: %s\n", szPath);
			bRet = false;
			break;
		}

		string strPath = szPath;

#ifdef _WIN32
		iconv ic;
		strPath = ic.U82A(strPath);
#endif

		bool bFolder = false;
		if (!strPath.empty() && ('/' == strPath.back())) {
			bFolder = true;
			strPath.pop_back();
		}

		if (strPath.empty()) {
			if (i < gi.number_entry - 1) {
				if (UNZ_OK != unzGoToNextFile(uf)) {
					bRet = false;
					break;
				}
			}
			continue;
		}

		if (NULL != callback) {
			if (!callback(uf, bFolder, strPath)) {
				bRet = false;
				break;
			}
		}

		if (i < gi.number_entry - 1) {
			if (UNZ_OK != unzGoToNextFile(uf)) {
				bRet = false;
				break;
			}
		}
	}

	unzClose(uf);
	return bRet;
}

bool Zip::_ReadFileFromZip(void* hZip, const string& strPath, const string& strRootFolder, uint64_t& totalExtracted, uint64_t& totalCompressed, uint64_t uCompSize, uint64_t uUncompSize, uint16_t uMethod)
{
	static const uint64_t kMaxSingleFileBytes = 2ULL * 1024 * 1024 * 1024;
	static const uint64_t kMaxTotalExtractBytes = 4ULL * 1024 * 1024 * 1024;
	if (uUncompSize > kMaxSingleFileBytes) {
		ZLog::ErrorV(">>> Zip: entry exceeds single-file cap (%s)\n", strPath.c_str());
		return false;
	}
	uint64_t effComp = (uMethod != 0 && uCompSize == 0) ? 1ULL : uCompSize;
	totalCompressed += (uCompSize > 0 ? uCompSize : (uMethod != 0 ? 1ULL : 0ULL));

	string strFile = strRootFolder + "/" + strPath;
	string strFolder = strFile;
	ZFile::PathRemoveFileSpec(strFolder);
	if (!ZFile::CreateFolder(strFolder.c_str())) {
		return false;
	}

	if (UNZ_OK != unzOpenCurrentFile(hZip)) {
		return false;
	}

	FILE* fp = NULL;
	_fopen64(fp, strFile.c_str(), "wb");
	if (NULL == fp) {
		unzCloseCurrentFile(hZip);
		return false;
	}

	bool bRet = true;
	uint64_t fileWritten = 0;
	uint32_t uBufSize = 512 * 1024;
	char* pbuff = (char*)malloc(uBufSize);
	if (NULL != pbuff) {
		int32_t nReaded = unzReadCurrentFile(hZip, pbuff, uBufSize);
		while (nReaded > 0) {
			fileWritten += (uint64_t)nReaded;
			totalExtracted += (uint64_t)nReaded;
			if (fileWritten > kMaxSingleFileBytes || totalExtracted > kMaxTotalExtractBytes) {
				ZLog::ErrorV(">>> Zip: extraction size limit exceeded (%s)\n", strPath.c_str());
				bRet = false;
				break;
			}
			if (effComp > 0 && fileWritten > (16ULL << 20) && (fileWritten / effComp) > 100ULL) {
				ZLog::ErrorV(">>> Zip: suspicious compression ratio (%s)\n", strPath.c_str());
				bRet = false;
				break;
			}
			if (totalCompressed > 0 && totalExtracted > (64ULL << 20) && (totalExtracted / totalCompressed) > 100ULL) {
				ZLog::ErrorV(">>> Zip: suspicious aggregate compression ratio (%s)\n", strPath.c_str());
				bRet = false;
				break;
			}
			if ((size_t)nReaded != fwrite(pbuff, 1, (size_t)nReaded, fp)) {
				bRet = false;
				break;
			}
			nReaded = unzReadCurrentFile(hZip, pbuff, uBufSize);
		}
		if (nReaded < 0) {
			bRet = false;
		}
		free(pbuff);
	} else {
		bRet = false;
	}

	if (fclose(fp) != 0) {
		bRet = false;
	}
	// Verify CRC-32 checksum returned by unzCloseCurrentFile.
	if (UNZ_OK != unzCloseCurrentFile(hZip)) {
		bRet = false;
	}
	return bRet;
}

static bool _IsPathSafe(const string& strPath)
{
	if (strPath.empty()) {
		return false;
	}

	string strNormalized = strPath;
	if (string::npos != strNormalized.find('\\') || string::npos != strNormalized.find('\0')) {
		return false;
	}
	if (strNormalized[0] == '/') {
		return false;
	}
#ifdef _WIN32
	if (string::npos != strNormalized.find(':')) {
		return false;
	}
#endif
	for (unsigned char c : strNormalized) {
		if (c < 0x20 || c == 0x7F) {
			return false;
		}
	}

	size_t start = 0;
	size_t len = strNormalized.size();
	while (start < len) {
		size_t end = strNormalized.find('/', start);
		if (end == string::npos) {
			end = len;
		}
		size_t compLen = end - start;
		if ((compLen == 2 && strNormalized[start] == '.' && strNormalized[start + 1] == '.') ||
			(compLen == 1 && strNormalized[start] == '.')) {
			return false;
		}
		start = end + 1;
	}
	return true;
}

bool Zip::_Extract(const char* zip_file, const char* output_folder)
{
	uint64_t totalExtracted = 0;
	uint64_t totalCompressed = 0;
	return _EnumZipItems(zip_file, [&](unzFile uFile, bool bFolder, const string& strPath) {
		if (!_IsPathSafe(strPath)) {
			ZLog::ErrorV(">>> Zip: Rejected unsafe path: %s\n", strPath.c_str());
			return false;
		}
		if (bFolder) {
			string dirPath = string(output_folder) + "/" + strPath;
			if (!ZFile::CreateFolder(dirPath.c_str())) {
				return false;
			}
		} else {
			unz_file_info64 fi = { 0 };
			if (UNZ_OK != unzGetCurrentFileInfo64(uFile, &fi, NULL, 0, NULL, 0, NULL, 0)) {
				return false;
			}
			if (!_ReadFileFromZip(uFile, strPath, output_folder, totalExtracted, totalCompressed, fi.compressed_size, fi.uncompressed_size, (uint16_t)fi.compression_method)) {
				return false;
			}
		}
		return true;
	});
}

bool Zip::Extract(const char* zip_file, const char* output_folder)
{
	ZFile::RemoveFolder(output_folder);
	if (!_Extract(zip_file, output_folder)) {
		ZFile::RemoveFolder(output_folder);
		return false;
	}
	return true;
}
