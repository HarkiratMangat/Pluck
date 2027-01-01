// Where a model gets room for its numbers while it runs. ONNX Runtime's own pool takes twice as much with every step, and reuses badly: the
// largest step of finding text on a full page needs 168 MB, and it took 268 for the first page of a document and 370 for each later one.
//
// Here all of it lies in one stretch, and each block goes into the first gap that is large enough. So what was touched once is used again and
// again, which is as quick, and the stretch gets hardly longer than it has to be. When the last run is over, all of it goes back to macOS.
#include <mach/mach.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "pool.h"

enum { before = 64, small = 16384, most_gaps = 1024 };
/// Only addresses. macOS puts memory behind them where something is written.
static const size_t whole = (size_t)8 << 30;
/// Right before each block. One that came from malloc has no size here.
typedef struct { size_t size; } Head;

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static char *stretch;
static struct { size_t start, size; } gaps[most_gaps];  // By where they are, and never two beside each other.
static int gap_count, runs, blocks;

static void close_stretch(void) {
    if (runs || blocks || !stretch) return;
    vm_deallocate(mach_task_self(), (vm_address_t)stretch, whole);
    stretch = NULL;
}
static void remove_gap(int i) { memmove(gaps + i, gaps + i + 1, (size_t)(--gap_count - i) * sizeof *gaps); }

static void *ORT_API_CALL take(OrtAllocator *self, size_t size) {
    if (size > whole) return NULL;
    size_t need = (size + before + 63) & ~(size_t)63;
    char *start = NULL;
    if (size >= small) {
        pthread_mutex_lock(&lock);
        // What a model keeps for good isn't asked for during a run, and would only stand in the way.
        if (runs && !stretch) {
            vm_address_t fresh = 0;
            if (vm_allocate(mach_task_self(), &fresh, whole, VM_FLAGS_ANYWHERE | VM_MAKE_TAG(VM_MEMORY_MALLOC_LARGE)) == KERN_SUCCESS) {
                stretch = (char *)fresh;
                gaps[0].start = 0;
                gaps[0].size = whole;
                gap_count = 1;
            }
        }
        // Giving back may need one more gap than there are now.
        if (runs && stretch && gap_count < most_gaps - 1) for (int i = 0; i < gap_count; i++) {
            if (gaps[i].size < need) continue;
            start = stretch + gaps[i].start;
            gaps[i].start += need;
            gaps[i].size -= need;
            if (!gaps[i].size) remove_gap(i);
            blocks++;
            break;
        }
        pthread_mutex_unlock(&lock);
    }
    int is_ours = start != NULL;
    if (!is_ours && posix_memalign((void **)&start, before, need)) return NULL;
    ((Head *)start)->size = is_ours ? need : 0;
    return start + before;
}

static void ORT_API_CALL give(OrtAllocator *self, void *block) {
    if (!block) return;
    char *start = (char *)block - before;
    size_t size = ((Head *)start)->size;
    if (!size) return free(start);
    pthread_mutex_lock(&lock);
    size_t at = (size_t)(start - stretch);
    int i = 0;
    while (i < gap_count && gaps[i].start < at) i++;
    int joins_last = i > 0 && gaps[i - 1].start + gaps[i - 1].size == at, joins_next = i < gap_count && at + size == gaps[i].start;
    if (joins_last && joins_next) { gaps[i - 1].size += size + gaps[i].size; remove_gap(i); }
    else if (joins_last) gaps[i - 1].size += size;
    else if (joins_next) { gaps[i].start = at; gaps[i].size += size; }
    else if (gap_count < most_gaps) {
        memmove(gaps + i + 1, gaps + i, (size_t)(gap_count++ - i) * sizeof *gaps);
        gaps[i].start = at;
        gaps[i].size = size;
    }  // Otherwise it stays unused until the stretch is closed.
    blocks--;
    close_stretch();
    pthread_mutex_unlock(&lock);
}

void pluck_pool_begin(void) {
    pthread_mutex_lock(&lock);
    runs++;
    pthread_mutex_unlock(&lock);
}
void pluck_pool_end(void) {
    pthread_mutex_lock(&lock);
    runs--;
    close_stretch();
    pthread_mutex_unlock(&lock);
}

static OrtMemoryInfo *place;
static const OrtMemoryInfo *ORT_API_CALL where(const OrtAllocator *self) { return place; }

OrtAllocator *pluck_pool(const OrtApi *api) {
    static OrtAllocator pool = { .version = ORT_API_VERSION, .Alloc = take, .Free = give, .Info = where, .Reserve = take };
    if (!place) {
        OrtStatus *status = api->CreateMemoryInfo("Cpu", OrtDeviceAllocator, 0, OrtMemTypeDefault, &place);
        if (status) { api->ReleaseStatus(status); place = NULL; }
    }
    return place ? &pool : NULL;
}
