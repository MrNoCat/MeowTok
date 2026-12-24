// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#pragma once
#include "archo.h"

class ZMachO
{
public:
	ZMachO();
	~ZMachO();

public:
	bool Init(const char* szFile);
	bool InitV(const char* szPath, ...);
	bool Free();
	void PrintInfo();
	bool CheckSignature() const;
	bool Sign(ZSignAsset* pSignAsset,
				bool bForce, 
				string strBundleId, 
				string strInfoSHA1, 
				string strInfoSHA256, 
				const string& strCodeResourcesData);
	bool InjectDylib(bool bWeakInject, const char* szDylibFile);
	bool EnsureRPath(const char* szRPath);
	void RemoveDylibs(const set<string>& setDylibs);

private:
	bool OpenFile(const char* szPath);
	bool CloseFile();

	bool NewArchO(uint8_t* pBase, uint32_t uLength);
	void FreeArchOes();
	bool ReallocCodeSignSpace();

private:
	size_t			m_sSize;
	string			m_strFile;
	uint8_t*		m_pBase;
	bool			m_bCSRealloced;
	vector<ZArchO*> m_arrArchOes;
};
