// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDRegionHook — region spoof: chosen country in the common params of feed/search
// requests + geo display gates (see CLDRegionHook.x). Not SIM-based since 0.19.
#import <Foundation/Foundation.h>

void CLDRegionInit(void);        // call once at load, after defaults are registered
void CLDRegionRefresh(void);     // re-read the settings cache
int  CLDRegionCount(void);       // number of countries in the picker
NSString *CLDRegionNameAt(int i);// display name for picker index
NSString *CLDRegionRealAwemeRegion(id aweme);   // AWEAwemeModel.region before the spoof
