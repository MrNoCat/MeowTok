// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#include "CLDRebind.h"
#include <dlfcn.h>
#include <string.h>
#include <mach/mach.h>
#include <mach/vm_map.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>

#ifndef SEG_DATA_CONST
#define SEG_DATA_CONST "__DATA_CONST"
#endif

static int CLDRebindSection(CLDRebinding *rb, size_t count, const struct section_64 *sect, intptr_t slide,
                            const struct nlist_64 *symtab, const char *strtab, const uint32_t *indirect) {
    const uint32_t *indices = indirect + sect->reserved1;
    void **slots = (void **)((uintptr_t)slide + sect->addr);
    size_t n = sect->size / sizeof(void *);
    int done = 0, madeWritable = 0;
    for (size_t i = 0; i < n; i++) {
        uint32_t symIndex = indices[i];
        if (symIndex == INDIRECT_SYMBOL_ABS || symIndex == INDIRECT_SYMBOL_LOCAL ||
            symIndex == (INDIRECT_SYMBOL_LOCAL | INDIRECT_SYMBOL_ABS)) continue;
        const char *name = strtab + symtab[symIndex].n_un.n_strx;
        if (name[0] != '_') continue;
        for (size_t j = 0; j < count; j++) {
            if (strcmp(name + 1, rb[j].name) != 0) continue;
            if (slots[i] == rb[j].replacement) break;   // already ours
            if (!madeWritable) {
                // __DATA_CONST is read-only after dyld; copy-on-write it for this image.
                kern_return_t kr = vm_protect(mach_task_self(), (vm_address_t)slots, sect->size, 0,
                                              VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
                if (kr != KERN_SUCCESS) return done;
                madeWritable = 1;
            }
            if (rb[j].original && !*rb[j].original) *rb[j].original = slots[i];
            slots[i] = rb[j].replacement;
            done++;
            break;
        }
    }
    return done;
}

static int CLDRebindImage(CLDRebinding *rb, size_t count, const struct mach_header_64 *header, intptr_t slide) {
    const struct segment_command_64 *linkedit = NULL;
    const struct symtab_command *symtabCmd = NULL;
    const struct dysymtab_command *dysymtabCmd = NULL;
    uintptr_t cur = (uintptr_t)header + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < header->ncmds; i++, cur += ((const struct load_command *)cur)->cmdsize) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmd == LC_SEGMENT_64 && strcmp(((const struct segment_command_64 *)lc)->segname, SEG_LINKEDIT) == 0)
            linkedit = (const struct segment_command_64 *)lc;
        else if (lc->cmd == LC_SYMTAB) symtabCmd = (const struct symtab_command *)lc;
        else if (lc->cmd == LC_DYSYMTAB) dysymtabCmd = (const struct dysymtab_command *)lc;
    }
    if (!linkedit || !symtabCmd || !dysymtabCmd || !dysymtabCmd->nindirectsyms) return 0;

    uintptr_t base = (uintptr_t)slide + linkedit->vmaddr - linkedit->fileoff;
    const struct nlist_64 *symtab = (const struct nlist_64 *)(base + symtabCmd->symoff);
    const char *strtab = (const char *)(base + symtabCmd->stroff);
    const uint32_t *indirect = (const uint32_t *)(base + dysymtabCmd->indirectsymoff);

    int done = 0;
    cur = (uintptr_t)header + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < header->ncmds; i++, cur += ((const struct load_command *)cur)->cmdsize) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmd != LC_SEGMENT_64) continue;
        const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
        if (strcmp(seg->segname, SEG_DATA) != 0 && strcmp(seg->segname, SEG_DATA_CONST) != 0) continue;
        const struct section_64 *sect = (const struct section_64 *)(cur + sizeof(struct segment_command_64));
        for (uint32_t s = 0; s < seg->nsects; s++) {
            uint32_t type = sect[s].flags & SECTION_TYPE;
            if (type == S_LAZY_SYMBOL_POINTERS || type == S_NON_LAZY_SYMBOL_POINTERS)
                done += CLDRebindSection(rb, count, &sect[s], slide, symtab, strtab, indirect);
        }
    }
    return done;
}

int CLDRebindSymbols(CLDRebinding *rebindings, size_t count, const char *pathNeedle, const char *skipNeedle) {
    int total = 0;
    uint32_t images = _dyld_image_count();
    for (uint32_t i = 0; i < images; i++) {
        const char *path = _dyld_get_image_name(i);
        const struct mach_header *mh = _dyld_get_image_header(i);
        if (!path || !mh || mh->magic != MH_MAGIC_64) continue;
        if (pathNeedle && !strstr(path, pathNeedle)) continue;
        if (skipNeedle && strstr(path, skipNeedle)) continue;
        total += CLDRebindImage(rebindings, count, (const struct mach_header_64 *)mh, _dyld_get_image_vmaddr_slide(i));
    }
    return total;
}
