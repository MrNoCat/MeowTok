// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#pragma once
#include "openssl.h"

class ZSign
{
public:
	
	static bool SlotGetCodeSlotsData(uint8_t* pSlotBase, uint8_t*& pCodeSlots, uint32_t& uCodeSlotsLength);
	static bool SlotBuildEntitlements(const string& strEntitlements, string& strOutput);
	static bool SlotBuildDerEntitlements(const string& strEntitlements, string& strOutput);
	static bool SlotBuildRequirements(const string& strBundleID, const string& strSubjectCN, string& strOutput);
	static bool SlotBuildCodeDirectory(bool bAlternate,
										uint8_t* pCodeBase,
										uint32_t uCodeLength,
										uint8_t* pCodeSlotsData,
										uint32_t uCodeSlotsDataLength,
										uint64_t execSegLimit,
										uint64_t execSegFlags,
										const string& strBundleId,
										const string& strTeamId,
										const string& strInfoPlistSHA,
										const string& strRequirementsSlotSHA,
										const string& strCodeResourcesSHA,
										const string& strEntitlementsSlotSHA,
										const string& strDerEntitlementsSlotSHA,
										bool isExecuteArch,
										bool isAdhoc,
										string& strOutput);
	
	static bool SlotBuildCMSSignature(ZSignAsset* pSignAsset,
										const string& strCodeDirectorySlot,
										const string& strAltnateCodeDirectorySlot,
										string& strOutput);

	static bool GetCodeSignatureCodeSlotsData(uint8_t* pCSBase, 
												uint8_t*& pCodeSlots1, 
												uint32_t& uCodeSlots1Length, 
												uint8_t*& pCodeSlots256, 
												uint32_t& uCodeSlots256Length);
	static bool GetCodeSignatureExistsCodeSlotsData(uint8_t* pCSBase,
													uint8_t*& pCodeSlots1Data,
													uint32_t& uCodeSlots1DataLength,
													uint8_t*& pCodeSlots256Data,
													uint32_t& uCodeSlots256DataLength,
													size_t uMaxLength = 0);
	static uint32_t GetCodeSignatureLength(uint8_t* pCSBase, size_t uMaxLength = 0);

	static string _DER(const jvalue& data);
	static void _DERLength(string& strBlob, uint64_t uLength);

	static bool ParseCodeSignature(uint8_t* pCSBase, size_t uMaxLength = 0);
	// SkyTok: pull the raw CSSLOT_ENTITLEMENTS plist out of an existing signature (empty if none).
	// Used by the on-device TrollStore export to preserve each binary's own entitlements, the way the
	// owner's ldid re-sign script does, instead of wiping them in ad-hoc mode.
	static bool ExtractEntitlements(uint8_t* pCSBase, string& strOut, size_t uMaxLength = 0);
	static bool SlotParseEntitlements(uint8_t* pSlotBase, CS_BlobIndex* pbi, size_t uMaxLength = 0);
	static bool SlotParseDerEntitlements(uint8_t* pSlotBase, CS_BlobIndex* pbi, size_t uMaxLength = 0);
	static bool SlotParseCodeDirectory(uint8_t* pSlotBase, CS_BlobIndex* pbi, size_t uMaxLength = 0);
	static bool SlotParseCMSSignature(uint8_t* pSlotBase, CS_BlobIndex* pbi, size_t uMaxLength = 0);
	static bool SlotParseRequirements(uint8_t* pSlotBase, CS_BlobIndex* pbi, size_t uMaxLength = 0);
	static void SlotParseGeneralTailer(uint8_t* pSlotBase, uint32_t uSlotLength);
	static uint32_t SlotParseGeneralHeader(const char* szSlotName, uint8_t* pSlotBase, CS_BlobIndex* pbi, size_t uMaxLength = 0);
};

