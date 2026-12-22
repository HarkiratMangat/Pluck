// Keeps the key that history is encrypted with, in the login keychain.
//
// macOS ties a keychain item to the exact build that made it. Pluck is not signed through Apple, so every update would be a
// stranger to its own key and people would be asked for their password. This service is that one build: it is compiled once,
// and the same files go into every release.
//
// It is an XPC service, so macOS itself tells it who is asking. It answers only a program that is signed with Pluck's
// certificate, carries Pluck's name, and has PluckHistory in its sealed Info.plist, which only hardened builds are given.
// The key travels in the reply and nowhere else. Checking the caller by its process number would not do: a program can ask
// first and turn into Pluck afterwards.
//
//     {"ask": "key"}      answers {"key": 32 bytes}, making one first if there is none, or {"refused": true}
//     {"ask": "forget"}   deletes it and answers {"done": true}, or {"refused": true}
#include <Security/Security.h>
#include <string.h>
#include <xpc/xpc.h>

#if !defined(CALLER) || !defined(SERVICE)
#error "CALLER is the code requirement the calling app has to meet, SERVICE the name of the keychain item"
#endif

static CFMutableDictionaryRef item(void) {
    CFMutableDictionaryRef q = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(q, kSecClass, kSecClassGenericPassword);
    CFDictionarySetValue(q, kSecAttrService, CFSTR(SERVICE));
    CFDictionarySetValue(q, kSecAttrAccount, CFSTR("key"));
    return q;
}

static bool get(UInt8 key[32]) {
    CFMutableDictionaryRef query = item();
    CFDictionarySetValue(query, kSecReturnData, kCFBooleanTrue);
    CFDataRef found = NULL;
    OSStatus status = SecItemCopyMatching(query, (CFTypeRef *)&found);
    CFRelease(query);
    if (status == errSecSuccess) {
        bool whole = CFDataGetLength(found) == 32;
        if (whole) CFDataGetBytes(found, CFRangeMake(0, 32), key);
        CFRelease(found);
        return whole;
    }
    if (status != errSecItemNotFound || SecRandomCopyBytes(kSecRandomDefault, 32, key) != errSecSuccess) return false;
    CFMutableDictionaryRef new = item();
    CFDataRef data = CFDataCreate(NULL, key, 32);
    CFDictionarySetValue(new, kSecValueData, data);
    CFDictionarySetValue(new, kSecAttrLabel, CFSTR("Pluck history"));
    CFDictionarySetValue(new, kSecAttrDescription, CFSTR("encryption key"));
    CFDictionarySetValue(new, kSecAttrSynchronizable, kCFBooleanFalse);
    status = SecItemAdd(new, NULL);
    CFRelease(data);
    CFRelease(new);
    return status == errSecSuccess;
}

static bool forget(void) {
    CFMutableDictionaryRef query = item();
    OSStatus status = SecItemDelete(query);
    CFRelease(query);
    return status == errSecSuccess || status == errSecItemNotFound;
}

static void answer(xpc_connection_t peer, xpc_object_t message) {
    if (xpc_get_type(message) != XPC_TYPE_DICTIONARY) return;
    xpc_object_t reply = xpc_dictionary_create_reply(message);
    if (!reply) return;
    const char *ask = xpc_dictionary_get_string(message, "ask");
    UInt8 key[32];
    if (ask && strcmp(ask, "key") == 0 && get(key)) xpc_dictionary_set_data(reply, "key", key, sizeof key);
    else if (ask && strcmp(ask, "forget") == 0 && forget()) xpc_dictionary_set_bool(reply, "done", true);
    else xpc_dictionary_set_bool(reply, "refused", true);
    memset_s(key, sizeof key, 0, sizeof key);
    xpc_connection_send_message(peer, reply);
    xpc_release(reply);
}

static void accept_peer(xpc_connection_t peer) {
    if (xpc_connection_set_peer_code_signing_requirement(peer, CALLER) != 0) { xpc_connection_cancel(peer); return; }
    xpc_connection_set_event_handler(peer, ^(xpc_object_t message) { answer(peer, message); });
    xpc_connection_resume(peer);
}

int main(void) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    SecKeychainSetUserInteractionAllowed(false);  // It may be refused, but never puts a question on the screen.
#pragma clang diagnostic pop
    xpc_main(accept_peer);
}
