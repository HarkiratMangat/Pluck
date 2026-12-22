// Keeps the key that history is encrypted with, in the login keychain.
//
// macOS ties a keychain item to the exact build that made it. Pluck is not signed through Apple, so every update would be a
// stranger to its own key and people would be asked for their password. This program is that one build: it is compiled once,
// and the same file goes into every release. It answers only to Pluck, signed with Pluck's certificate, and never asks for
// anything on screen.
//
//     keeper get      writes the 32-byte key to standard output, making one first if there is none
//     keeper forget   deletes it
//
// Exit status: 0 done, 2 bad request, 3 the keychain is locked or refused, 4 the caller is not Pluck.
#include <Security/Security.h>
#include <string.h>
#include <unistd.h>

#ifndef CALLER
#error "CALLER is the code requirement the calling app has to meet"
#endif
#ifndef SERVICE
#define SERVICE "app.pluck.mac.history"
#endif

static int caller_is_pluck(void) {
    pid_t pid = getppid();
    CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &pid);
    CFDictionaryRef who = CFDictionaryCreate(NULL, (const void *[]){kSecGuestAttributePid}, (const void *[]){number}, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    SecCodeRef code = NULL;
    SecRequirementRef requirement = NULL;
    if (SecCodeCopyGuestWithAttributes(NULL, who, kSecCSDefaultFlags, &code) != errSecSuccess) return 0;
    if (SecRequirementCreateWithString(CFSTR(CALLER), kSecCSDefaultFlags, &requirement) != errSecSuccess) return 0;
    // Still the same parent afterwards, so the answer goes to the process that was checked.
    return SecCodeCheckValidity(code, kSecCSDefaultFlags, requirement) == errSecSuccess && getppid() == pid;
}

static CFMutableDictionaryRef item(void) {
    CFMutableDictionaryRef q = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(q, kSecClass, kSecClassGenericPassword);
    CFDictionarySetValue(q, kSecAttrService, CFSTR(SERVICE));
    CFDictionarySetValue(q, kSecAttrAccount, CFSTR("key"));
    return q;
}

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    if (!caller_is_pluck()) return 4;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    SecKeychainSetUserInteractionAllowed(false);
#pragma clang diagnostic pop

    if (strcmp(argv[1], "forget") == 0) {
        OSStatus s = SecItemDelete(item());
        return s == errSecSuccess || s == errSecItemNotFound ? 0 : 3;
    }
    if (strcmp(argv[1], "get") != 0) return 2;

    CFMutableDictionaryRef q = item();
    CFDictionarySetValue(q, kSecReturnData, kCFBooleanTrue);
    CFDataRef found = NULL;
    OSStatus s = SecItemCopyMatching(q, (CFTypeRef *)&found);
    UInt8 key[32];
    if (s == errSecSuccess && CFDataGetLength(found) == sizeof key) {
        CFDataGetBytes(found, CFRangeMake(0, sizeof key), key);
    } else if (s == errSecItemNotFound) {
        if (SecRandomCopyBytes(kSecRandomDefault, sizeof key, key) != errSecSuccess) return 3;
        CFMutableDictionaryRef add = item();
        CFDictionarySetValue(add, kSecValueData, CFDataCreate(NULL, key, sizeof key));
        CFDictionarySetValue(add, kSecAttrLabel, CFSTR("Pluck history"));
        CFDictionarySetValue(add, kSecAttrDescription, CFSTR("encryption key"));
        CFDictionarySetValue(add, kSecAttrSynchronizable, kCFBooleanFalse);
        if (SecItemAdd(add, NULL) != errSecSuccess) return 3;
    } else {
        return 3;
    }
    ssize_t n = write(STDOUT_FILENO, key, sizeof key);
    memset_s(key, sizeof key, 0, sizeof key);
    return n == 32 ? 0 : 3;
}
