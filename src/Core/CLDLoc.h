// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// CLDLoc — the mod's interface language (app.language: "en" default, "ru", "uk", "be";
// owner 0.42). Every user-facing string in the sources stays Russian and goes through CLDL():
// the table (CLDLocTable.h, generated from Core/loc.tsv) gives the English / Ukrainian /
// Belarusian text; a string missing there shows in Russian (never empty).
#import <Foundation/Foundation.h>

NSString *CLDL(NSString *ru);
NSString *CLDLang(void);   // "en" / "ru" / "uk" / "be"
