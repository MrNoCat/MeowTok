// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#include "common.h"
#include "json.h"
#include "archo.h"
#include "signing.h"

ZArchO::ZArchO()
{
	m_pBase = NULL;
	m_uLength = 0;
	m_uCodeLength = 0;
	m_pSignBase = NULL;
	m_uSignLength = 0;
	m_pHeader = NULL;
	m_uHeaderSize = 0;
	m_uFileType = 0;
	m_bEncrypted = false;
	m_b64Bit = false;
	m_bBigEndian = false;
	m_bEnoughSpace = true;
	m_pCodeSignSegment = NULL;
	m_pLinkEditSegment = NULL;
	m_uLoadCommandsFreeSpace = 0;
	m_uExecSegLimit = 0;
	m_uNeededSignLength = 0;
}

bool ZArchO::Init(uint8_t* pBase, uint32_t uLength)
{
	if (NULL == pBase || uLength < sizeof(mach_header)) {
		return false;
	}

	m_pBase = pBase;
	m_uLength = uLength;
	if (uLength > UINT32_MAX - 16) {
		return false;
	}
	m_uCodeLength = (uLength % 16 == 0) ? uLength : uLength + 16 - (uLength % 16);
	m_pHeader = (mach_header*)m_pBase;
	if (MH_MAGIC != m_pHeader->magic && MH_CIGAM != m_pHeader->magic && MH_MAGIC_64 != m_pHeader->magic && MH_CIGAM_64 != m_pHeader->magic) {
		return false;
	}

	m_uFileType = BO(m_pHeader->filetype);
	m_b64Bit = (MH_MAGIC_64 == m_pHeader->magic || MH_CIGAM_64 == m_pHeader->magic) ? true : false;
	m_bBigEndian = (MH_CIGAM == m_pHeader->magic || MH_CIGAM_64 == m_pHeader->magic) ? true : false;
	m_uHeaderSize = m_b64Bit ? sizeof(mach_header_64) : sizeof(mach_header);
	if (uLength < m_uHeaderSize) {
		return false;
	}

	uint32_t uSizeOfCmds = BO(m_pHeader->sizeofcmds);
	uint32_t uNumCmds = BO(m_pHeader->ncmds);
	if ((size_t)uSizeOfCmds > (size_t)(m_uLength - m_uHeaderSize)) {
		return false;
	}
	uint8_t* pLoadCommand = m_pBase + m_uHeaderSize;
	uint8_t* pEnd = pLoadCommand + uSizeOfCmds;
	uint32_t uMinDataOffset = UINT32_MAX;
	uint32_t uCmdAlign = m_b64Bit ? 8u : 4u;
	for (uint32_t i = 0; i < uNumCmds; i++) {
		if ((size_t)(pEnd - pLoadCommand) < sizeof(load_command)) {
			return false;
		}
		load_command* plc = (load_command*)pLoadCommand;
		uint32_t uCmdSize = BO(plc->cmdsize);
		if (uCmdSize < sizeof(load_command) || (uCmdSize % uCmdAlign) != 0 || (size_t)uCmdSize > (size_t)(pEnd - pLoadCommand)) {
			return false;
		}
		switch (BO(plc->cmd)) {
		case LC_SEGMENT:
		{
			if (uCmdSize < sizeof(segment_command)) {
				return false;
			}
			segment_command* seglc = (segment_command*)pLoadCommand;
			uint32_t segFileOff = BO(seglc->fileoff);
			uint32_t segFileSize = BO(seglc->filesize);
			if (segFileOff > 0 && segFileSize > 0 && segFileOff < uMinDataOffset) {
				uMinDataOffset = segFileOff;
			}
			uint32_t nsects = BO(seglc->nsects);
			if ((size_t)nsects > (uCmdSize - sizeof(segment_command)) / sizeof(section)) {
				return false;
			}
			for (uint32_t j = 0; j < nsects; j++) {
				section* sect = (section*)((pLoadCommand + sizeof(segment_command)) + sizeof(section) * j);
				uint32_t sOff = BO(sect->offset);
				uint32_t sSize = BO(sect->size);
				if (sOff > 0 && sSize > 0 && sOff < uMinDataOffset) {
					uMinDataOffset = sOff;
				}
				if (0 == strncmp("__TEXT", seglc->segname, 16) && 0 == strncmp("__info_plist", sect->sectname, 16)) {
					if ((size_t)sOff <= m_uLength && (size_t)sSize <= m_uLength - (size_t)sOff && sSize <= (4u << 20)) {
						m_strInfoPlist.append((const char*)m_pBase + sOff, sSize);
					}
				}
			}
			if (0 == strncmp("__TEXT", seglc->segname, 16)) {
				m_uExecSegLimit = seglc->vmsize;
			} else if (0 == strncmp("__LINKEDIT", seglc->segname, 16)) {
				m_pLinkEditSegment = pLoadCommand;
			}
		}
		break;
		case LC_SEGMENT_64:
		{
			if (uCmdSize < sizeof(segment_command_64)) {
				return false;
			}
			segment_command_64* seglc = (segment_command_64*)pLoadCommand;
			uint64_t segFileOff = m_bBigEndian ? LE(seglc->fileoff) : seglc->fileoff;
			uint64_t segFileSize = m_bBigEndian ? LE(seglc->filesize) : seglc->filesize;
			if (segFileOff > 0 && segFileSize > 0 && segFileOff < uMinDataOffset) {
				uMinDataOffset = (uint32_t)segFileOff;
			}
			uint32_t nsects = BO(seglc->nsects);
			if ((size_t)nsects > (uCmdSize - sizeof(segment_command_64)) / sizeof(section_64)) {
				return false;
			}
			for (uint32_t j = 0; j < nsects; j++) {
				section_64* sect = (section_64*)((pLoadCommand + sizeof(segment_command_64)) + sizeof(section_64) * j);
				uint32_t sOff = BO(sect->offset);
				uint64_t sSize = m_bBigEndian ? LE(sect->size) : sect->size;
				if (sOff > 0 && sSize > 0 && sOff < uMinDataOffset) {
					uMinDataOffset = sOff;
				}
				if (0 == strncmp("__TEXT", seglc->segname, 16) && 0 == strncmp("__info_plist", sect->sectname, 16)) {
					if ((size_t)sOff <= m_uLength && sSize <= (uint64_t)(m_uLength - sOff) && sSize <= (4u << 20)) {
						m_strInfoPlist.append((const char*)m_pBase + sOff, (size_t)sSize);
					}
				}
			}
			if (0 == strncmp("__TEXT", seglc->segname, 16)) {
				m_uExecSegLimit = seglc->vmsize;
			} else if (0 == strncmp("__LINKEDIT", seglc->segname, 16)) {
				m_pLinkEditSegment = pLoadCommand;
			}
		}
		break;
		case LC_ENCRYPTION_INFO:
		case LC_ENCRYPTION_INFO_64:
		{
			if (uCmdSize < sizeof(encryption_info_command)) {
				return false;
			}
			encryption_info_command* crypt_cmd = (encryption_info_command*)pLoadCommand;
			if (BO(crypt_cmd->cryptid) >= 1) {
				m_bEncrypted = true;
			}
		}
		break;
		case LC_CODE_SIGNATURE:
		{
			if (uCmdSize < sizeof(codesignature_command)) {
				return false;
			}
			codesignature_command* pcslc = (codesignature_command*)pLoadCommand;
			uint32_t uDataOff = BO(pcslc->dataoff);
			if (uDataOff > m_uLength) {
				return false;
			}
			m_pCodeSignSegment = pLoadCommand;
			m_uCodeLength = uDataOff;
			m_pSignBase = m_pBase + m_uCodeLength;
			size_t uMaxSigLen = (size_t)(m_uLength - m_uCodeLength);
			m_uSignLength = ZSign::GetCodeSignatureLength(m_pSignBase, uMaxSigLen);
			ZSign::ExtractEntitlements(m_pSignBase, m_strExistEntitlements, uMaxSigLen);
		}
		break;
		}

		pLoadCommand += uCmdSize;
	}

	uint64_t uCmdsEnd = (uint64_t)m_uHeaderSize + (uint64_t)uSizeOfCmds;
	if (uMinDataOffset != UINT32_MAX && uMinDataOffset <= m_uLength && (uint64_t)uMinDataOffset > uCmdsEnd) {
		m_uLoadCommandsFreeSpace = (uint32_t)((uint64_t)uMinDataOffset - uCmdsEnd);
	}

	return true;
}

const char* ZArchO::GetArch(int cpuType, int cpuSubType)
{
	switch (cpuType) {
	case CPU_TYPE_ARM:
	{
		switch (cpuSubType) {
		case CPU_SUBTYPE_ARM_V6:
			return "armv6";
			break;
		case CPU_SUBTYPE_ARM_V7:
			return "armv7";
			break;
		case CPU_SUBTYPE_ARM_V7S:
			return "armv7s";
			break;
		case CPU_SUBTYPE_ARM_V7K:
			return "armv7k";
			break;
		case CPU_SUBTYPE_ARM_V8:
			return "armv8";
			break;
		}
	}
	break;
	case CPU_TYPE_ARM64:
	{
		switch (cpuSubType) {
		case CPU_SUBTYPE_ARM64_ALL:
			return "arm64";
			break;
		case CPU_SUBTYPE_ARM64_V8:
			return "arm64v8";
			break;
		case 2:
			return "arm64e";
			break;
		}
	}
	break;
	case CPU_TYPE_ARM64_32:
	{
		switch (cpuSubType) {
		case CPU_SUBTYPE_ARM64_ALL:
			return "arm64_32";
			break;
		case CPU_SUBTYPE_ARM64_32_V8:
			return "arm64e_32";
			break;
		}
	}
	break;
	case CPU_TYPE_X86:
	{
		return "x86_32";
	}
	break;
	case CPU_TYPE_X86_64:
	{
		return "x86_64";
	}
	break;
	}
	return "unknown";
}

const char* ZArchO::GetFileType(uint32_t uFileType)
{
	switch (uFileType) {
	case MH_OBJECT:
		return "MH_OBJECT";
		break;
	case MH_EXECUTE:
		return "MH_EXECUTE";
		break;
	case MH_FVMLIB:
		return "MH_FVMLIB";
		break;
	case MH_CORE:
		return "MH_CORE";
		break;
	case MH_PRELOAD:
		return "MH_PRELOAD";
		break;
	case MH_DYLIB:
		return "MH_DYLIB";
		break;
	case MH_DYLINKER:
		return "MH_DYLINKER";
		break;
	case MH_BUNDLE:
		return "MH_BUNDLE";
		break;
	case MH_DYLIB_STUB:
		return "MH_DYLIB_STUB";
		break;
	case MH_DSYM:
		return "MH_DSYM";
		break;
	case MH_KEXT_BUNDLE:
		return "MH_KEXT_BUNDLE";
		break;
	}
	return "MH_UNKNOWN";
}

uint32_t ZArchO::BO(uint32_t uValue)
{
	return m_bBigEndian ? LE(uValue) : uValue;
}

bool ZArchO::IsExecute()
{
	if (NULL != m_pHeader) {
		return (MH_EXECUTE == BO(m_pHeader->filetype));
	}
	return false;
}

bool ZArchO::IsSigned() const 
{
	if (NULL == m_pSignBase || m_uSignLength <= 0) {
		ZLog::PrintV("File is not signed.\n");
		return false;
	}
	
	ZLog::PrintV("File is signed.\n");
	return true;
}

void ZArchO::PrintInfo()
{
	if (NULL == m_pHeader) {
		return;
	}

	ZLog::Print("------------------------------------------------------------------\n");
	ZLog::Print(">>> MachO Info: \n");
	ZLog::PrintV("\tFileType: \t%s\n", GetFileType(BO(m_pHeader->filetype)));
	ZLog::PrintV("\tTotalSize: \t%u (%s)\n", m_uLength, ZUtil::FormatSize(m_uLength).c_str());
	ZLog::PrintV("\tPlatform: \t%u\n", m_b64Bit ? 64 : 32);
	ZLog::PrintV("\tCPUArch: \t%s\n", GetArch(BO(m_pHeader->cputype), BO(m_pHeader->cpusubtype)));
	ZLog::PrintV("\tCPUType: \t0x%x\n", BO(m_pHeader->cputype));
	ZLog::PrintV("\tCPUSubType: \t0x%x\n", BO(m_pHeader->cpusubtype));
	ZLog::PrintV("\tBigEndian: \t%d\n", m_bBigEndian);
	ZLog::PrintV("\tEncrypted: \t%d\n", m_bEncrypted);
	ZLog::PrintV("\tCommandCount: \t%d\n", BO(m_pHeader->ncmds));
	ZLog::PrintV("\tCodeLength: \t%d (%s)\n", m_uCodeLength, ZUtil::FormatSize(m_uCodeLength).c_str());
	ZLog::PrintV("\tSignLength: \t%d (%s)\n", m_uSignLength, ZUtil::FormatSize(m_uSignLength).c_str());
	ZLog::PrintV("\tSpareLength: \t%d (%s)\n", m_uLength - m_uCodeLength - m_uSignLength, ZUtil::FormatSize(m_uLength - m_uCodeLength - m_uSignLength).c_str());

	uint32_t uPrintCmdsSize = BO(m_pHeader->sizeofcmds);
	if ((size_t)m_uHeaderSize + (size_t)uPrintCmdsSize > (size_t)m_uLength) {
		return;
	}
	uint8_t* pLoadCommand = m_pBase + m_uHeaderSize;
	uint8_t* pCmdEnd = pLoadCommand + uPrintCmdsSize;
	for (uint32_t i = 0; i < BO(m_pHeader->ncmds); i++) {
		if ((size_t)(pCmdEnd - pLoadCommand) < sizeof(load_command)) break;
		load_command* plc = (load_command*)pLoadCommand;
		uint32_t uCmdSize = BO(plc->cmdsize);
		if (uCmdSize < sizeof(load_command) || (uCmdSize % 4u) != 0 || (size_t)uCmdSize > (size_t)(pCmdEnd - pLoadCommand)) break;
		if (LC_VERSION_MIN_IPHONEOS == BO(plc->cmd) && uCmdSize >= sizeof(load_command) + 4) {
			ZLog::PrintV("\tMIN_IPHONEOS: \t0x%x\n", *((uint32_t*)(pLoadCommand + sizeof(load_command))));
		} else if (LC_RPATH == BO(plc->cmd) && uCmdSize > sizeof(load_command) + 4) {
			const char* szRpath = (const char*)(pLoadCommand + sizeof(load_command) + 4);
			size_t nRpath = strnlen(szRpath, (size_t)(uCmdSize - sizeof(load_command) - 4));
			ZLog::PrintV("\tLC_RPATH: \t%.*s\n", (int)nRpath, szRpath);
		}
		pLoadCommand += uCmdSize;
	}

	bool bHasWeakDylib = false;
	ZLog::PrintV("\tLC_LOAD_DYLIB: \n");
	pLoadCommand = m_pBase + m_uHeaderSize;
	for (uint32_t i = 0; i < BO(m_pHeader->ncmds); i++) {
		if ((size_t)(pCmdEnd - pLoadCommand) < sizeof(load_command)) break;
		load_command* plc = (load_command*)pLoadCommand;
		uint32_t uCmdSize = BO(plc->cmdsize);
		if (uCmdSize < sizeof(load_command) || (uCmdSize % 4u) != 0 || (size_t)uCmdSize > (size_t)(pCmdEnd - pLoadCommand)) break;
		if (LC_LOAD_DYLIB == BO(plc->cmd) && uCmdSize >= sizeof(dylib_command)) {
			dylib_command* dlc = (dylib_command*)pLoadCommand;
			uint32_t off = BO(dlc->dylib.name.offset);
			if (off >= sizeof(dylib_command) && off < uCmdSize) {
				const char* szDylib = (const char*)(pLoadCommand + off);
				size_t dLen = strnlen(szDylib, (size_t)(uCmdSize - off));
				ZLog::PrintV("\t\t\t%.*s\n", (int)dLen, szDylib);
			}
		} else if (LC_LOAD_WEAK_DYLIB == BO(plc->cmd)) {
			bHasWeakDylib = true;
		}
		pLoadCommand += uCmdSize;
	}

	if (bHasWeakDylib) {
		ZLog::PrintV("\tLC_LOAD_WEAK_DYLIB: \n");
		pLoadCommand = m_pBase + m_uHeaderSize;
		for (uint32_t i = 0; i < BO(m_pHeader->ncmds); i++) {
			if ((size_t)(pCmdEnd - pLoadCommand) < sizeof(load_command)) break;
			load_command* plc = (load_command*)pLoadCommand;
			uint32_t uCmdSize = BO(plc->cmdsize);
			if (uCmdSize < sizeof(load_command) || (uCmdSize % 4u) != 0 || (size_t)uCmdSize > (size_t)(pCmdEnd - pLoadCommand)) break;
			if (LC_LOAD_WEAK_DYLIB == BO(plc->cmd) && uCmdSize >= sizeof(dylib_command)) {
				dylib_command* dlc = (dylib_command*)pLoadCommand;
				uint32_t off = BO(dlc->dylib.name.offset);
				if (off >= sizeof(dylib_command) && off < uCmdSize) {
					const char* szDylib = (const char*)(pLoadCommand + off);
					size_t dLen = strnlen(szDylib, (size_t)(uCmdSize - off));
					ZLog::PrintV("\t\t\t%.*s (weak)\n", (int)dLen, szDylib);
				}
			}
			pLoadCommand += uCmdSize;
		}
	}

	if (!m_strInfoPlist.empty()) {
		ZLog::Print("\n>>> Embedded Info.plist: \n");
		ZLog::PrintV("\tlength: \t%lu\n", m_strInfoPlist.size());

		string strInfoPlist = m_strInfoPlist;
		ZUtil::StringReplace(strInfoPlist, "\n", "\n\t\t\t");
		ZLog::PrintV("\tcontent: \t%s\n", strInfoPlist.c_str());

		ZSHA::PrintData1("\tSHA-1:  \t", m_strInfoPlist);
		ZSHA::PrintData256("\tSHA-256:\t", m_strInfoPlist);
	}

	if (NULL == m_pSignBase || m_uSignLength <= 0 || m_uCodeLength > m_uLength) {
		ZLog::Warn(">>> Can't find CodeSignature segment!\n");
	} else {
		ZSign::ParseCodeSignature(m_pSignBase, (size_t)(m_uLength - m_uCodeLength));
	}

	ZLog::Print("------------------------------------------------------------------\n");
}

bool ZArchO::BuildCodeSignature(ZSignAsset* pSignAsset, 
	bool bForce, 
	const string& strBundleId, 
	const string& strInfoSHA1, 
	const string& strInfoSHA256, 
	const string& strCodeResourcesSHA1, 
	const string& strCodeResourcesSHA256, 
	string& strOutput)
{
	string strRequirementsSlot;
	string strEntitlementsSlot;
	string strDerEntitlementsSlot;

	string strEmptyEntitlements = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict/>\n</plist>\n";
	// SkyTok (TrollStore 2.0.9 regression): its installer aborts the whole app when a nested Mach-O
	// (a framework/dylib binary — the injected mod, the ElleKit/CydiaSubstrate shim) has an EMPTY
	// entitlements blob. In AD-HOC signing (the «Собрать IPA без подписи» / TrollStore export, p12Path
	// is empty) nested binaries get a minimal NON-EMPTY entitlements instead of <dict/>. The app
	// executable still carries its real entitlements; real (p12) signing is untouched. Matches the
	// desktop fix in build/repack.sh --trollstore. (Fixed in TrollStore 2.0.10; this helps 2.0.9 too.)
	string strMinEntitlements = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict>\n\t<key>get-task-allow</key>\n\t<true/>\n</dict>\n</plist>\n";
	// SkyTok (TrollStore export): in ad-hoc mode keep each binary's OWN entitlements (the owner's
	// ldid -e / -S<ents> re-sign), so the TikTok executable keeps its keychain groups / associated-
	// domains (login + links) and every binary carries a non-empty, matching plist + DER blob — no
	// empty blob for TrollStore 2.0.9 to abort on (175). Real (p12/provisioning) signing is unchanged.
	// Patcher 1.2.0 (owner's crash log, Dopamine iOS 15: «Library not loaded: @rpath/MusicallyCore… code
	// signature invalid (errno=1)»): a nested binary that never had entitlements now gets NO entitlements
	// blob — exactly what the owner's working fakesign script (ldid -e → ldid -S) produces. Before, every such
	// framework got a get-task-allow=true blob and CS_EXECSEG_ALLOW_UNSIGNED, which ldid never writes into
	// a library; MusicallyCore is just the first framework dyld loads. strMinEntitlements is kept unused
	// for reference (TrollStore 2.0.9 is fixed upstream since 2.0.10).
	(void)strMinEntitlements;
	string strEnt, strDerEnt;
	if (pSignAsset->m_bAdhoc) {
		if (!m_strExistEntitlements.empty()) {
			strEnt = m_strExistEntitlements;
		}
		strDerEnt = strEnt;
	} else {
		strEnt = IsExecute() ? pSignAsset->m_strEntitleData : strEmptyEntitlements;
		strDerEnt = IsExecute() ? pSignAsset->m_strEntitleData : "";
	}
	ZSign::SlotBuildRequirements(strBundleId, pSignAsset->m_strSubjectCN, strRequirementsSlot);
	ZSign::SlotBuildEntitlements(strEnt, strEntitlementsSlot);
	ZSign::SlotBuildDerEntitlements(strDerEnt, strDerEntitlementsSlot);

	string strRequirementsSlotSHA1;
	string strRequirementsSlotSHA256;
	if (strRequirementsSlot.empty()) { //empty
		strRequirementsSlotSHA1.append(20, 0);
		strRequirementsSlotSHA256.append(32, 0);
	} else {
		ZSHA::SHA(strRequirementsSlot, strRequirementsSlotSHA1, strRequirementsSlotSHA256);
	}

	string strEntitlementsSlotSHA1;
	string strEntitlementsSlotSHA256;
	if (strEntitlementsSlot.empty()) { //empty
		strEntitlementsSlotSHA1.append(20, 0);
		strEntitlementsSlotSHA256.append(32, 0);
	} else {
		ZSHA::SHA(strEntitlementsSlot, strEntitlementsSlotSHA1, strEntitlementsSlotSHA256);
	}

	string strDerEntitlementsSlotSHA1;
	string strDerEntitlementsSlotSHA256;
	if (strDerEntitlementsSlot.empty()) { //empty
		strDerEntitlementsSlotSHA1.append(20, 0);
		strDerEntitlementsSlotSHA256.append(32, 0);
	} else {
		ZSHA::SHA(strDerEntitlementsSlot, strDerEntitlementsSlotSHA1, strDerEntitlementsSlotSHA256);
	}

	uint8_t* pCodeSlots1Data = NULL;
	uint8_t* pCodeSlots256Data = NULL;
	uint32_t uCodeSlots1DataLength = 0;
	uint32_t uCodeSlots256DataLength = 0;
	if (!bForce && NULL != m_pSignBase && m_uCodeLength <= m_uLength) {
		ZSign::GetCodeSignatureExistsCodeSlotsData(m_pSignBase, pCodeSlots1Data, uCodeSlots1DataLength, pCodeSlots256Data, uCodeSlots256DataLength, (size_t)(m_uLength - m_uCodeLength));
	}

	uint64_t uExecSegFlags = 0;
	if (MH_EXECUTE == m_uFileType) {
		// MAIN_BINARY must be set on the main executable for any signature flavour
		// (ad-hoc, single-binary, or full CMS). Without it, codesign --verify on
		// macOS rejects the signature as "invalid".
		uExecSegFlags = CS_EXECSEG_MAIN_BINARY;
	}

	// ALLOW_UNSIGNED is a development-only flag. It must be set *only* when
	// get-task-allow is actually true (debug build), not merely present in
	// the entitlements plist. Distribution profiles include
	// <key>get-task-allow</key><false/> and must keep this flag cleared -- Apple
	// codesign never sets ALLOW_UNSIGNED for such signatures.
	if (!strEntitlementsSlot.empty()) {
		const char* pEnt = strEntitlementsSlot.data() + 8; // skip blob header
		const char* pKey = strstr(pEnt, "<key>get-task-allow</key>");
		if (NULL != pKey) {
			const char* pTrue  = strstr(pKey, "<true/>");
			const char* pFalse = strstr(pKey, "<false/>");
			if (NULL != pTrue && (NULL == pFalse || pTrue < pFalse)) {
				uExecSegFlags |= CS_EXECSEG_ALLOW_UNSIGNED;
			}
		}
	}

	string strCodeDirectorySlot;
	string strAltnateCodeDirectorySlot;
	if (!pSignAsset->m_bSHA256Only) {
		if (!ZSign::SlotBuildCodeDirectory(false,
			m_pBase,
			m_uCodeLength,
			pCodeSlots1Data,
			uCodeSlots1DataLength,
			m_uExecSegLimit,
			uExecSegFlags,
			strBundleId,
			pSignAsset->m_strTeamId,
			strInfoSHA1,
			strRequirementsSlotSHA1,
			strCodeResourcesSHA1,
			strEntitlementsSlotSHA1,
			strDerEntitlementsSlotSHA1,
			IsExecute(),
			pSignAsset->m_bAdhoc,
			strCodeDirectorySlot)) {
			ZLog::Error(">>> Build SHA1 CodeDirectory failed!\n");
			return false;
		}
	}

	if (!ZSign::SlotBuildCodeDirectory(true,
		m_pBase,
		m_uCodeLength,
		pCodeSlots256Data,
		uCodeSlots256DataLength,
		m_uExecSegLimit,
		uExecSegFlags,
		strBundleId,
		pSignAsset->m_strTeamId,
		strInfoSHA256,
		strRequirementsSlotSHA256,
		strCodeResourcesSHA256,
		strEntitlementsSlotSHA256,
		strDerEntitlementsSlotSHA256,
		IsExecute(),
		pSignAsset->m_bAdhoc,
		strAltnateCodeDirectorySlot)) {
		ZLog::Error(">>> Build SHA256 CodeDirectory failed!\n");
		return false;
	}
	if (pSignAsset->m_bSHA256Only) {
		// SHA256-based code directory is usually the alternate; however, make it the primary (and only)
		// code directory if `m_bUseSHA256Only == true`.
		strAltnateCodeDirectorySlot.swap(strCodeDirectorySlot);
	}

	string strCMSSignatureSlot;
	if (!pSignAsset->m_bAdhoc) { //adhoc remove cms signature slot
		if (!ZSign::SlotBuildCMSSignature(pSignAsset, strCodeDirectorySlot, strAltnateCodeDirectorySlot, strCMSSignatureSlot)) {
			ZLog::Error(">>> Build CMS signature failed!\n");
			return false;
		}
	}

	uint32_t uCodeDirectorySlotLength = (uint32_t)strCodeDirectorySlot.size();
	uint32_t uRequirementsSlotLength = (uint32_t)strRequirementsSlot.size();
	uint32_t uEntitlementsSlotLength = (uint32_t)strEntitlementsSlot.size();
	uint32_t uDerEntitlementsLength = (uint32_t)strDerEntitlementsSlot.size();
	uint32_t uAltnateCodeDirectorySlotLength = (uint32_t)strAltnateCodeDirectorySlot.size();
	uint32_t uCMSSignatureSlotLength = (uint32_t)strCMSSignatureSlot.size();

	uint32_t uCodeSignBlobCount = 0;
	uCodeSignBlobCount += (uCodeDirectorySlotLength > 0) ? 1 : 0;
	uCodeSignBlobCount += (uRequirementsSlotLength > 0) ? 1 : 0;
	uCodeSignBlobCount += (uEntitlementsSlotLength > 0) ? 1 : 0;
	uCodeSignBlobCount += (uDerEntitlementsLength > 0) ? 1 : 0;
	uCodeSignBlobCount += (uAltnateCodeDirectorySlotLength > 0) ? 1 : 0;
	uCodeSignBlobCount += (uCMSSignatureSlotLength > 0) ? 1 : 0;

	uint32_t uSuperBlobHeaderLength = sizeof(CS_SuperBlob) + uCodeSignBlobCount * sizeof(CS_BlobIndex);
	uint32_t uCodeSignLength = uSuperBlobHeaderLength +
		uCodeDirectorySlotLength +
		uRequirementsSlotLength +
		uEntitlementsSlotLength +
		uDerEntitlementsLength +
		uAltnateCodeDirectorySlotLength +
		uCMSSignatureSlotLength;

	vector<CS_BlobIndex> arrBlobIndexes;
	if (uCodeDirectorySlotLength > 0) {
		CS_BlobIndex blob;
		blob.type = BE((uint32_t)CSSLOT_CODEDIRECTORY);
		blob.offset = BE(uSuperBlobHeaderLength);
		arrBlobIndexes.push_back(blob);
	}

	if (uRequirementsSlotLength > 0) {
		CS_BlobIndex blob;
		blob.type = BE((uint32_t)CSSLOT_REQUIREMENTS);
		blob.offset = BE(uSuperBlobHeaderLength + uCodeDirectorySlotLength);
		arrBlobIndexes.push_back(blob);
	}

	if (uEntitlementsSlotLength > 0) {
		CS_BlobIndex blob;
		blob.type = BE((uint32_t)CSSLOT_ENTITLEMENTS);
		blob.offset = BE(uSuperBlobHeaderLength + uCodeDirectorySlotLength + uRequirementsSlotLength);
		arrBlobIndexes.push_back(blob);
	}

	if (uDerEntitlementsLength > 0) {
		CS_BlobIndex blob;
		blob.type = BE((uint32_t)CSSLOT_DER_ENTITLEMENTS);
		blob.offset = BE(uSuperBlobHeaderLength + uCodeDirectorySlotLength + uRequirementsSlotLength + uEntitlementsSlotLength);
		arrBlobIndexes.push_back(blob);
	}

	if (uAltnateCodeDirectorySlotLength > 0) {
		CS_BlobIndex blob;
		blob.type = BE((uint32_t)CSSLOT_ALTERNATE_CODEDIRECTORIES);
		blob.offset = BE(uSuperBlobHeaderLength + uCodeDirectorySlotLength + uRequirementsSlotLength + uEntitlementsSlotLength + uDerEntitlementsLength);
		arrBlobIndexes.push_back(blob);
	}

	if (uCMSSignatureSlotLength > 0) {
		CS_BlobIndex blob;
		blob.type = BE((uint32_t)CSSLOT_SIGNATURESLOT);
		blob.offset = BE(uSuperBlobHeaderLength + uCodeDirectorySlotLength + uRequirementsSlotLength + uEntitlementsSlotLength + uDerEntitlementsLength + uAltnateCodeDirectorySlotLength);
		arrBlobIndexes.push_back(blob);
	}

	CS_SuperBlob superblob;
	superblob.magic = BE((uint32_t)CSMAGIC_EMBEDDED_SIGNATURE);
	superblob.length = BE(uCodeSignLength);
	superblob.count = BE(uCodeSignBlobCount);

	strOutput.clear();
	strOutput.reserve(uCodeSignLength);
	strOutput.append((const char*)&superblob, sizeof(superblob));
	for (size_t i = 0; i < arrBlobIndexes.size(); i++) {
		CS_BlobIndex& blob = arrBlobIndexes[i];
		strOutput.append((const char*)&blob, sizeof(blob));
	}
	strOutput += strCodeDirectorySlot;
	strOutput += strRequirementsSlot;
	strOutput += strEntitlementsSlot;
	strOutput += strDerEntitlementsSlot;
	strOutput += strAltnateCodeDirectorySlot;
	strOutput += strCMSSignatureSlot;

	if (ZLog::IsDebug()) {
		ZFile::WriteFile("./.zsign_debug/Requirements.slot.new", strRequirementsSlot);
		ZFile::WriteFile("./.zsign_debug/Entitlements.slot.new", strEntitlementsSlot);
		ZFile::WriteFile("./.zsign_debug/Entitlements.der.slot.new", strDerEntitlementsSlot);
		if (strEntitlementsSlot.size() > 8) {
			ZFile::WriteFile("./.zsign_debug/Entitlements.plist.new", strEntitlementsSlot.data() + 8, strEntitlementsSlot.size() - 8);
		}
		ZFile::WriteFile("./.zsign_debug/CodeDirectory_SHA1.slot.new", strCodeDirectorySlot);
		ZFile::WriteFile("./.zsign_debug/CodeDirectory_SHA256.slot.new", strAltnateCodeDirectorySlot);
		ZFile::WriteFile("./.zsign_debug/CMSSignature.slot.new", strCMSSignatureSlot);
		if (strCMSSignatureSlot.size() > 8) {
			ZFile::WriteFile("./.zsign_debug/CMSSignature.der.new", strCMSSignatureSlot.data() + 8, strCMSSignatureSlot.size() - 8);
		}
		ZFile::WriteFile("./.zsign_debug/CodeSignature.blob.new", strOutput);
	}

	return true;
}

bool ZArchO::Sign(ZSignAsset* pSignAsset, 
					bool bForce, 
					const string& strBundleId, 
					const string& strInfoSHA1, 
					const string& strInfoSHA256, 
					const string& strCodeResourcesData)
{
	if (NULL == m_pSignBase) {
		m_bEnoughSpace = false;
		ZLog::Warn(">>> Can't find CodeSignature segment!\n");
		return false;
	}

	string strCodeResourcesSHA1;
	string strCodeResourcesSHA256;
	if (strCodeResourcesData.empty()) {
		strCodeResourcesSHA1.append(20, 0);
		strCodeResourcesSHA256.append(32, 0);
	} else {
		ZSHA::SHA(strCodeResourcesData, strCodeResourcesSHA1, strCodeResourcesSHA256);
	}

	string strCodeSignBlob;
	if (!BuildCodeSignature(pSignAsset, bForce, strBundleId, strInfoSHA1, strInfoSHA256, strCodeResourcesSHA1, strCodeResourcesSHA256, strCodeSignBlob)) {
		ZLog::Error(">>> Build CodeSignature failed!\n");
		return false;
	}

	if (m_uCodeLength > m_uLength || strCodeSignBlob.size() > (size_t)(m_uLength - m_uCodeLength)) {
		m_bEnoughSpace = false;
		m_uNeededSignLength = (strCodeSignBlob.size() <= UINT32_MAX) ? (uint32_t)strCodeSignBlob.size() : 0;
		size_t avail = (m_uCodeLength <= m_uLength) ? (size_t)(m_uLength - m_uCodeLength) : 0;
		ZLog::WarnV(">>> No enough CodeSignature space (now: %zu, need: %zu).\n", avail, strCodeSignBlob.size());
		return false;
	}

	memcpy(m_pBase + m_uCodeLength, strCodeSignBlob.data(), strCodeSignBlob.size());
	return true;
}

uint32_t ZArchO::ReallocCodeSignSpace(const string& strNewFile, uint32_t uMinSignSize)
{
	ZFile::RemoveFile(strNewFile.c_str());

	uint32_t uReqSig = std::max(uMinSignSize, m_uNeededSignLength);
	uint64_t uEstSig = (uint64_t)ZUtil::ByteAlign(((m_uCodeLength / 4096) + 1) * (20 + 32), 4096) + 32768ULL;
	if (uReqSig > 0) {
		uint64_t uReqAligned = (uint64_t)ZUtil::ByteAlign(uReqSig, 4096) + 16384ULL;
		if (uReqAligned > uEstSig) uEstSig = uReqAligned;
	}
	uint64_t uNewLength64 = (uint64_t)m_uCodeLength + uEstSig;
	if (NULL == m_pLinkEditSegment || uNewLength64 > UINT32_MAX) {
		return 0;
	}
	// If this slice already has LC_CODE_SIGNATURE and enough room (e.g. second slice in a FAT binary),
	// copy it unchanged instead of aborting the whole FAT rebuild.
	if (uNewLength64 <= m_uLength) {
		if (NULL != m_pCodeSignSegment) {
			if (!ZFile::AppendFile(strNewFile.c_str(), (const char*)m_pBase, m_uLength)) {
				return 0;
			}
			return m_uLength;
		}
		uNewLength64 = (uint64_t)m_uLength + 16384ULL;
		if (uNewLength64 > UINT32_MAX) return 0;
	}
	uint32_t uNewLength = (uint32_t)uNewLength64;

	// Patch header & load commands in a scratch copy so a write failure never corrupts the MAP_SHARED original.
	uint32_t uCurCmds = BO(m_pHeader->sizeofcmds);
	size_t uPatchPrefix = (size_t)m_uHeaderSize + (size_t)uCurCmds + (NULL == m_pCodeSignSegment ? sizeof(codesignature_command) : 0);
	if (uPatchPrefix > (size_t)m_uLength) {
		return 0;
	}
	vector<uint8_t> headerCopy(m_pBase, m_pBase + uPatchPrefix);
	mach_header* pHdr = (mach_header*)headerCopy.data();
	uint8_t* pLinkEdit = headerCopy.data() + (size_t)(m_pLinkEditSegment - m_pBase);
	uint8_t* pCodeSign = m_pCodeSignSegment ? (headerCopy.data() + (size_t)(m_pCodeSignSegment - m_pBase)) : NULL;

	load_command* pseglc = (load_command*)pLinkEdit;
	switch (BO(pseglc->cmd)) {
	case LC_SEGMENT:
	{
		segment_command* seglc = (segment_command*)pLinkEdit;
		uint32_t uFileOff = BO(seglc->fileoff);
		if (uFileOff > uNewLength) return 0;
		seglc->vmsize = ZUtil::ByteAlign(BO(seglc->vmsize) + (uNewLength - m_uLength), 4096);
		seglc->vmsize = BO(seglc->vmsize);
		seglc->filesize = uNewLength - uFileOff;
		seglc->filesize = BO(seglc->filesize);
	}
	break;
	case LC_SEGMENT_64:
	{
		segment_command_64* seglc = (segment_command_64*)pLinkEdit;
		uint64_t uFileOff = m_bBigEndian ? LE(seglc->fileoff) : seglc->fileoff;
		uint64_t uVmSize = m_bBigEndian ? LE(seglc->vmsize) : seglc->vmsize;
		if (uFileOff > uNewLength) return 0;
		uint64_t uNewVm = ((uVmSize + (uint64_t)(uNewLength - m_uLength)) + 4095ULL) & ~4095ULL;
		uint64_t uNewFs = (uint64_t)uNewLength - uFileOff;
		seglc->vmsize = m_bBigEndian ? LE(uNewVm) : uNewVm;
		seglc->filesize = m_bBigEndian ? LE(uNewFs) : uNewFs;
	}
	break;
	}

	codesignature_command* pcslc = (codesignature_command*)pCodeSign;
	if (NULL == pcslc) {
		if (m_uLoadCommandsFreeSpace < sizeof(codesignature_command) ||
			(size_t)m_uHeaderSize + (size_t)uCurCmds + sizeof(codesignature_command) > (size_t)m_uLength) {
			ZLog::Error(">>> Can't find free space of LoadCommands for CodeSignature!\n");
			return 0;
		}
		for (size_t z = 0; z < sizeof(codesignature_command); z++) {
			if (headerCopy[m_uHeaderSize + uCurCmds + z] != 0) {
				ZLog::Error(">>> LoadCommands tail is non-zero; refusing to overwrite for CodeSignature!\n");
				return 0;
			}
		}

		pcslc = (codesignature_command*)(headerCopy.data() + m_uHeaderSize + uCurCmds);
		pcslc->cmd = BO(LC_CODE_SIGNATURE);
		pcslc->cmdsize = BO((uint32_t)sizeof(codesignature_command));
		pcslc->dataoff = BO(m_uCodeLength);
		pHdr->ncmds = BO(BO(pHdr->ncmds) + 1);
		pHdr->sizeofcmds = BO(uCurCmds + (uint32_t)sizeof(codesignature_command));
	}
	pcslc->datasize = BO(uNewLength - m_uCodeLength);

	if (!ZFile::AppendFile(strNewFile.c_str(), (const char*)headerCopy.data(), headerCopy.size())) {
		ZFile::RemoveFile(strNewFile.c_str());
		return 0;
	}
	if (m_uLength > headerCopy.size()) {
		if (!ZFile::AppendFile(strNewFile.c_str(), (const char*)(m_pBase + headerCopy.size()), m_uLength - headerCopy.size())) {
			ZFile::RemoveFile(strNewFile.c_str());
			return 0;
		}
	}

	string strPadding;
	strPadding.append(uNewLength - m_uLength, 0);
	if (!ZFile::AppendFile(strNewFile.c_str(), strPadding)) {
		ZFile::RemoveFile(strNewFile.c_str());
		return 0;
	}

	return uNewLength;
}

bool ZArchO::InjectDylib(bool bWeakInject, const char* szDylibFile)
{
	if (NULL == m_pHeader || NULL == szDylibFile) {
		return false;
	}

	uint32_t uCurSizeOfCmds = BO(m_pHeader->sizeofcmds);
	if ((size_t)m_uHeaderSize + (size_t)uCurSizeOfCmds > (size_t)m_uLength) {
		return false;
	}
	uint8_t* pLoadCommand = m_pBase + m_uHeaderSize;
	uint8_t* pEnd = pLoadCommand + uCurSizeOfCmds;
	for (uint32_t i = 0; i < BO(m_pHeader->ncmds); i++) {
		if ((size_t)(pEnd - pLoadCommand) < sizeof(load_command)) {
			return false;
		}
		load_command* plc = (load_command*)pLoadCommand;
		uint32_t uCmdSize = BO(plc->cmdsize);
		if (uCmdSize < sizeof(load_command) || (uCmdSize % 4u) != 0 || (size_t)uCmdSize > (size_t)(pEnd - pLoadCommand)) {
			return false;
		}
		uint32_t uLoadType = BO(plc->cmd);
		if ((LC_LOAD_DYLIB == uLoadType || LC_LOAD_WEAK_DYLIB == uLoadType) && uCmdSize >= sizeof(dylib_command)) {
			dylib_command* dlc = (dylib_command*)pLoadCommand;
			uint32_t nameOff = BO(dlc->dylib.name.offset);
			if (nameOff >= sizeof(dylib_command) && nameOff < uCmdSize) {
				const char* szDylib = (const char*)(pLoadCommand + nameOff);
				size_t maxLen = (size_t)(uCmdSize - nameOff);
				size_t dLen = strnlen(szDylib, maxLen);
				if (dLen == strlen(szDylibFile) && 0 == memcmp(szDylib, szDylibFile, dLen)) {
					if ((bWeakInject && (LC_LOAD_WEAK_DYLIB != uLoadType)) || (!bWeakInject && (LC_LOAD_DYLIB != uLoadType))) {
						dlc->cmd = BO((uint32_t)(bWeakInject ? LC_LOAD_WEAK_DYLIB : LC_LOAD_DYLIB));
						const char* oldLoadType = bWeakInject ? "LC_LOAD_DYLIB" : "LC_LOAD_WEAK_DYLIB";
						const char* newLoadType = bWeakInject ? "LC_LOAD_WEAK_DYLIB" : "LC_LOAD_DYLIB";
						ZLog::WarnV(">>>\t\t %s -> %s\n", oldLoadType, newLoadType);
					}
					return true;
				}
			}
		}
		pLoadCommand += uCmdSize;
	}

	size_t sDylibFileLength = strlen(szDylibFile);
	if (sDylibFileLength > 4096) {
		return false;
	}
	uint32_t uDylibFileLength = (uint32_t)sDylibFileLength;
	uint32_t uDylibFilePadding = (8 - uDylibFileLength % 8);
	uint32_t uDylibCommandSize = (uint32_t)sizeof(dylib_command) + uDylibFileLength + uDylibFilePadding;
	if (m_uLoadCommandsFreeSpace < uDylibCommandSize ||
		(size_t)m_uHeaderSize + (size_t)uCurSizeOfCmds + (size_t)uDylibCommandSize > (size_t)m_uLength) {
		ZLog::Error(">>> Can't find free space of LoadCommands for LC_LOAD_DYLIB or LC_LOAD_WEAK_DYLIB!\n");
		return false;
	}
	const uint8_t* pFreeSlot = m_pBase + m_uHeaderSize + uCurSizeOfCmds;
	for (uint32_t z = 0; z < uDylibCommandSize; z++) {
		if (pFreeSlot[z] != 0) {
			ZLog::Error(">>> LoadCommands padding is non-zero; refusing to overwrite for InjectDylib!\n");
			return false;
		}
	}

	//add
	dylib_command* dlc = (dylib_command*)(m_pBase + m_uHeaderSize + uCurSizeOfCmds);
	dlc->cmd = BO((uint32_t)(bWeakInject ? LC_LOAD_WEAK_DYLIB : LC_LOAD_DYLIB));
	dlc->cmdsize = BO(uDylibCommandSize);
	dlc->dylib.name.offset = BO((uint32_t)sizeof(dylib_command));
	dlc->dylib.timestamp = BO((uint32_t)2);
	dlc->dylib.current_version = 0;
	dlc->dylib.compatibility_version = 0;

	string strDylibFile = szDylibFile;
	strDylibFile.append(uDylibFilePadding, 0);

	uint8_t* pDylibFile = (uint8_t*)dlc + sizeof(dylib_command);
	memcpy(pDylibFile, strDylibFile.data(), strDylibFile.size());

	m_pHeader->ncmds = BO(BO(m_pHeader->ncmds) + 1);
	m_pHeader->sizeofcmds = BO(uCurSizeOfCmds + uDylibCommandSize);
	m_uLoadCommandsFreeSpace -= uDylibCommandSize;

	return true;
}

bool ZArchO::EnsureRPath(const char* szRPath)
{
	if (NULL == m_pHeader || NULL == szRPath) {
		return false;
	}
	size_t sLen = strlen(szRPath);
	if (sLen == 0 || sLen > 4096) {
		return false;
	}
	uint32_t uCurSizeOfCmds = BO(m_pHeader->sizeofcmds);
	if ((size_t)m_uHeaderSize + (size_t)uCurSizeOfCmds > (size_t)m_uLength) {
		return false;
	}
	uint8_t* pLoadCommand = m_pBase + m_uHeaderSize;
	uint8_t* pEnd = pLoadCommand + uCurSizeOfCmds;
	for (uint32_t i = 0; i < BO(m_pHeader->ncmds); i++) {
		if ((size_t)(pEnd - pLoadCommand) < sizeof(load_command)) {
			return false;
		}
		load_command* plc = (load_command*)pLoadCommand;
		uint32_t uCmdSize = BO(plc->cmdsize);
		if (uCmdSize < sizeof(load_command) || (uCmdSize % 4u) != 0 || (size_t)uCmdSize > (size_t)(pEnd - pLoadCommand)) {
			return false;
		}
		if (LC_RPATH == BO(plc->cmd) && uCmdSize > 12) {
			uint32_t pathOff = BO(*((uint32_t*)(pLoadCommand + 8)));
			if (pathOff >= 12 && pathOff < uCmdSize) {
				const char* pExisting = (const char*)(pLoadCommand + pathOff);
				size_t existLen = strnlen(pExisting, (size_t)(uCmdSize - pathOff));
				if (existLen == sLen && 0 == memcmp(pExisting, szRPath, sLen)) {
					return true;
				}
			}
		}
		pLoadCommand += uCmdSize;
	}

	uint32_t uRaw = 12u + (uint32_t)sLen + 1u;
	uint32_t uCmdSize = (uRaw + 7u) & ~7u;
	if (m_uLoadCommandsFreeSpace < uCmdSize ||
		(size_t)m_uHeaderSize + (size_t)uCurSizeOfCmds + (size_t)uCmdSize > (size_t)m_uLength) {
		ZLog::Error(">>> Can't find free space of LoadCommands for LC_RPATH!\n");
		return false;
	}
	uint8_t* pSlot = m_pBase + m_uHeaderSize + uCurSizeOfCmds;
	for (uint32_t z = 0; z < uCmdSize; z++) {
		if (pSlot[z] != 0) {
			ZLog::Error(">>> LoadCommands padding is non-zero; refusing to overwrite for LC_RPATH!\n");
			return false;
		}
	}
	uint32_t* pHdr = (uint32_t*)pSlot;
	pHdr[0] = BO((uint32_t)LC_RPATH);
	pHdr[1] = BO(uCmdSize);
	pHdr[2] = BO((uint32_t)12u);
	memcpy(pSlot + 12, szRPath, sLen);
	m_pHeader->ncmds = BO(BO(m_pHeader->ncmds) + 1);
	m_pHeader->sizeofcmds = BO(uCurSizeOfCmds + uCmdSize);
	m_uLoadCommandsFreeSpace -= uCmdSize;
	return true;
}

void ZArchO::RemoveDylibs(const set<string>& setDylibs)
{
	if (NULL == m_pHeader) {
		return;
	}
	uint32_t old_load_command_size = BO(m_pHeader->sizeofcmds);
	if (old_load_command_size == 0 || (size_t)m_uHeaderSize + (size_t)old_load_command_size > (size_t)m_uLength) {
		return;
	}
	uint8_t* pStart = m_pBase + m_uHeaderSize;
	uint8_t* pEnd = pStart + old_load_command_size;
	uint8_t* pLoadCommand = pStart;
	uint8_t* new_load_command_buf = (uint8_t*)malloc(old_load_command_size);
	if (NULL == new_load_command_buf) {
		return;
	}

	memset(new_load_command_buf, 0, old_load_command_size);
	uint32_t new_load_command_size = 0;
	uint32_t clear_num = 0;
	uint32_t clear_data_size = 0;
	uint32_t totalCmds = BO(m_pHeader->ncmds);
	for (uint32_t i = 0; i < totalCmds; i++) {
		if ((size_t)(pEnd - pLoadCommand) < sizeof(load_command)) {
			free(new_load_command_buf);
			return;
		}
		load_command* plc = (load_command*)pLoadCommand;
		uint32_t load_command_size = BO(plc->cmdsize);
		if (load_command_size < sizeof(load_command) || (load_command_size % 4u) != 0 || (size_t)load_command_size > (size_t)(pEnd - pLoadCommand)) {
			free(new_load_command_buf);
			return;
		}
		if ((LC_LOAD_DYLIB == BO(plc->cmd) || LC_LOAD_WEAK_DYLIB == BO(plc->cmd)) && load_command_size >= sizeof(dylib_command)) {
			dylib_command* dlc = (dylib_command*)pLoadCommand;
			uint32_t nameOff = BO(dlc->dylib.name.offset);
			if (nameOff >= sizeof(dylib_command) && nameOff < load_command_size) {
				const char* szDylib = (const char*)(pLoadCommand + nameOff);
				size_t dLen = strnlen(szDylib, (size_t)(load_command_size - nameOff));
				string dylibName(szDylib, dLen);
				if (setDylibs.count(dylibName) > 0) {
					ZLog::PrintV("\t\t\t%s\tclear\n", dylibName.c_str());
					clear_num++;
					clear_data_size += load_command_size;
					pLoadCommand += load_command_size;
					continue;
				}
				ZLog::PrintV("\t\t\t%s\n", dylibName.c_str());
			}
		}
		if ((size_t)new_load_command_size + (size_t)load_command_size > (size_t)old_load_command_size) {
			free(new_load_command_buf);
			return;
		}
		memcpy(new_load_command_buf + new_load_command_size, pLoadCommand, load_command_size);
		new_load_command_size += load_command_size;
		pLoadCommand += load_command_size;
	}

	m_pHeader->ncmds = BO(totalCmds - clear_num);
	m_pHeader->sizeofcmds = BO(new_load_command_size);
	memset(pStart, 0, old_load_command_size);
	memcpy(pStart, new_load_command_buf, new_load_command_size);
	free(new_load_command_buf);

	// Refresh cached load-command pointers and free space after shifting commands left.
	if (old_load_command_size >= new_load_command_size) {
		m_uLoadCommandsFreeSpace += (old_load_command_size - new_load_command_size);
	}
	m_pLinkEditSegment = NULL;
	m_pCodeSignSegment = NULL;
	uint8_t* pScan = pStart;
	uint8_t* pScanEnd = pStart + new_load_command_size;
	for (uint32_t i = 0; i < totalCmds - clear_num; i++) {
		if ((size_t)(pScanEnd - pScan) < sizeof(load_command)) break;
		load_command* plc = (load_command*)pScan;
		uint32_t csz = BO(plc->cmdsize);
		if (csz < sizeof(load_command) || (size_t)csz > (size_t)(pScanEnd - pScan)) break;
		uint32_t cmd = BO(plc->cmd);
		if (cmd == LC_SEGMENT && csz >= sizeof(segment_command)) {
			segment_command* seg = (segment_command*)pScan;
			if (0 == strncmp("__LINKEDIT", seg->segname, 16)) m_pLinkEditSegment = pScan;
		} else if (cmd == LC_SEGMENT_64 && csz >= sizeof(segment_command_64)) {
			segment_command_64* seg = (segment_command_64*)pScan;
			if (0 == strncmp("__LINKEDIT", seg->segname, 16)) m_pLinkEditSegment = pScan;
		} else if (cmd == LC_CODE_SIGNATURE && csz >= sizeof(codesignature_command)) {
			m_pCodeSignSegment = pScan;
		}
		pScan += csz;
	}
}
