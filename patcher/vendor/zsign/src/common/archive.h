// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#pragma once

#include "common.h"

class Zip
{
public:
	
	static bool Archive(const string& strFolder, const string& strZipFile, int nZipLevel);
	static bool Extract(const char* zip_file, const char* output_folder);

private:
	typedef function<bool(void* hFile, bool bFolder, const string& strPath)> enum_zip_items_callback;

private:
	static bool _EnumZipItems(const char* zip_file, enum_zip_items_callback callback);
	static bool _ReadFileFromZip(void* hZip, const string& strPath, const string& strRootFolder, uint64_t& totalExtracted, uint64_t& totalCompressed, uint64_t uCompSize, uint64_t uUncompSize, uint16_t uMethod);
	static bool _Extract(const char* zip_file, const char* output_folder);
	static bool _WriteFileToZip(void* hZip, const string& strFile, const string& strRootFolder, int zip_level);
	static bool _CreateFolderToZip(void* hZip, const string& strFolder, const string& strRootFolder, int zip_level);
	static void GetModificationTime(const char* path, void* zi);
};
