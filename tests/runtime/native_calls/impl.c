#include "native_smoke.h"

int native_accept(struct NativeNode *node, NativeCallback callback) {
    if (node) node->value = callback(node->value);
    return node ? node->value : callback(41);
}
