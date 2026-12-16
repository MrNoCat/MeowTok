// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#include "CLDRebind.h"
#include <dlfcn.h>
#include <stdatomic.h>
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
                            const struct nlist_64 *symtab, uint32_t nsyms,
                            const char *strtab, uint32_t strsize,
                            const uint32_t *indirect, uint32_t nindirect, int isDataConst) {
    if (sect->reserved1 >= nindirect) return 0;
    const uint32_t *indices = indirect + sect->reserved1;
    void **slots = (void **)((uintptr_t)slide + sect->addr);
    size_t n = sect->size / sizeof(void *);
    size_t maxN = (size_t)(nindirect - sect->reserved1);
    if (n > maxN) n = maxN;
    int done = 0, madeWritable = 0;
    for (size_t i = 0; i < n; i++) {
        uint32_t symIndex = indices[i];
        if (symIndex == INDIRECT_SYMBOL_ABS || symIndex == INDIRECT_SYMBOL_LOCAL ||
            symIndex == (INDIRECT_SYMBOL_LOCAL | INDIRECT_SYMBOL_ABS)) continue;
        if (symIndex >= nsyms) continue;
        uint32_t strx = symtab[symIndex].n_un.n_strx;
        if (strx >= strsize) continue;
        const char *name = strtab + strx;
        size_t maxLen = (size_t)(strsize - strx);
        if (maxLen < 2 || name[0] != '_' || strnlen(name, maxLen) == maxLen) continue;
        for (size_t j = 0; j < count; j++) {
            if (strcmp(name + 1, rb[j].name) != 0) continue;
            void *curVal = atomic_load_explicit((_Atomic(void *) *)&slots[i], memory_order_relaxed);
            if (curVal == rb[j].replacement) break;   // already ours
            if (!madeWritable) {
                vm_prot_t prot = VM_PROT_READ | VM_PROT_WRITE | (isDataConst ? VM_PROT_COPY : 0);
                kern_return_t kr = vm_protect(mach_task_self(), (vm_address_t)slots, sect->size, 0, prot);
                if (kr != KERN_SUCCESS && !isDataConst)
                    kr = vm_protect(mach_task_self(), (vm_address_t)slots, sect->size, 0,
                                    VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
                if (kr != KERN_SUCCESS) return done;
                madeWritable = 1;
            }
            if (rb[j].original && !*rb[j].original) *rb[j].original = curVal;
            atomic_store_explicit((_Atomic(void *) *)&slots[i], rb[j].replacement, memory_order_release);
            done++;
            break;
        }
    }
    if (madeWritable && isDataConst) {
        (void)vm_protect(mach_task_self(), (vm_address_t)slots, sect->size, 0, VM_PROT_READ);
    }
    return done;
}

static int CLDRebindImage(CLDRebinding *rb, size_t count, const struct mach_header_64 *header, intptr_t slide) {
    const struct segment_command_64 *linkedit = NULL;
    const struct symtab_command *symtabCmd = NULL;
    const struct dysymtab_command *dysymtabCmd = NULL;
    uintptr_t cur = (uintptr_t)header + sizeof(struct mach_header_64);
    uintptr_t end = cur + header->sizeofcmds;
    for (uint32_t i = 0; i < header->ncmds && cur + sizeof(struct load_command) <= end; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmdsize < sizeof(struct load_command) || cur + lc->cmdsize > end) break;
        if (lc->cmd == LC_SEGMENT_64 && lc->cmdsize >= sizeof(struct segment_command_64) &&
            strncmp(((const struct segment_command_64 *)lc)->segname, SEG_LINKEDIT, 16) == 0)
            linkedit = (const struct segment_command_64 *)lc;
        else if (lc->cmd == LC_SYMTAB && lc->cmdsize >= sizeof(struct symtab_command))
            symtabCmd = (const struct symtab_command *)lc;
        else if (lc->cmd == LC_DYSYMTAB && lc->cmdsize >= sizeof(struct dysymtab_command))
            dysymtabCmd = (const struct dysymtab_command *)lc;
        cur += lc->cmdsize;
    }
    if (!linkedit || !symtabCmd || !dysymtabCmd || !dysymtabCmd->nindirectsyms || !symtabCmd->nsyms || !symtabCmd->strsize) return 0;

    uint64_t leStart = linkedit->fileoff;
    uint64_t leEnd = leStart + linkedit->filesize;
    if (leEnd < leStart) return 0;
    uint64_t symBytes = (uint64_t)symtabCmd->nsyms * sizeof(struct nlist_64);
    uint64_t indBytes = (uint64_t)dysymtabCmd->nindirectsyms * sizeof(uint32_t);
    if (symtabCmd->symoff < leStart || symtabCmd->symoff + symBytes > leEnd || symtabCmd->symoff + symBytes < symtabCmd->symoff) return 0;
    if (symtabCmd->stroff < leStart || symtabCmd->stroff + (uint64_t)symtabCmd->strsize > leEnd || symtabCmd->stroff + (uint64_t)symtabCmd->strsize < symtabCmd->stroff) return 0;
    if (dysymtabCmd->indirectsymoff < leStart || dysymtabCmd->indirectsymoff + indBytes > leEnd || dysymtabCmd->indirectsymoff + indBytes < dysymtabCmd->indirectsymoff) return 0;

    uintptr_t base = (uintptr_t)slide + linkedit->vmaddr - linkedit->fileoff;
    const struct nlist_64 *symtab = (const struct nlist_64 *)(base + symtabCmd->symoff);
    const char *strtab = (const char *)(base + symtabCmd->stroff);
    const uint32_t *indirect = (const uint32_t *)(base + dysymtabCmd->indirectsymoff);

    int done = 0;
    cur = (uintptr_t)header + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < header->ncmds && cur + sizeof(struct load_command) <= end; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmdsize < sizeof(struct load_command) || cur + lc->cmdsize > end) break;
        if (lc->cmd == LC_SEGMENT_64 && lc->cmdsize >= sizeof(struct segment_command_64)) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            int isDataConst = (strncmp(seg->segname, SEG_DATA_CONST, 16) == 0);
            if (isDataConst || strncmp(seg->segname, SEG_DATA, 16) == 0) {
                const struct section_64 *sect = (const struct section_64 *)(cur + sizeof(struct segment_command_64));
                uint32_t maxSects = (uint32_t)((lc->cmdsize - sizeof(struct segment_command_64)) / sizeof(struct section_64));
                uint32_t nsects = seg->nsects < maxSects ? seg->nsects : maxSects;
                for (uint32_t s = 0; s < nsects; s++) {
                    uint32_t type = sect[s].flags & SECTION_TYPE;
                    if (type == S_LAZY_SYMBOL_POINTERS || type == S_NON_LAZY_SYMBOL_POINTERS)
                        done += CLDRebindSection(rb, count, &sect[s], slide, symtab, symtabCmd->nsyms,
                                                 strtab, symtabCmd->strsize, indirect, dysymtabCmd->nindirectsyms, isDataConst);
                }
            }
        }
        cur += lc->cmdsize;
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
