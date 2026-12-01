# Quick start

This page takes you from an empty `MODULE.bazel` to a built Celix bundle.
It assumes a Bazel workspace with bzlmod enabled and C/C++ compilation working.

## Requirements

The repository ships [`bazelw`](../../bazelw) (Linux / macOS) and [`bazelw.bat`](../../bazelw.bat) (Windows) wrapper scripts that download [Bazelisk](https://github.com/bazelbuild/bazelisk) and use the Bazel version pinned in [`.bazelversion`](../../.bazelversion).
No pre-installed Bazel is required.
Just run `./bazelw` (or `bazelw` on Windows) instead of `bazel`.

If you prefer a system Bazel, Bazel 7+ with bzlmod is recommended.

Build-tool dependencies (`rules_cc`, `rules_pkg`, etc.) and the `celix` framework module are declared in `MODULE.bazel` and resolved automatically by bzlmod.
You do **not** need to add them to your own module.

The canonical framework package comes from the released **`celix` Bazel module**, provided transitively through `rules_celix` (`bazel_dep(celix, 2.4.0)`):

- **`@celix//:framework`**: headers-only target for bundle activators.
- **`@celix//:framework_static`**: full static framework archive, embedded by the `celix_container` runner.

So bundles link `@celix//:framework` directly and the runnable container needs no consumer-side `@celix`.
Users supplying their own framework continue to pass their own target via `@celix//:framework`.

The only thing you need to provide yourself is your bundle's activator sources.

## 1. Add the ruleset to your `MODULE.bazel`

Until the module is on BCR, point at a local checkout or a git commit:

```python
# MODULE.bazel

bazel_dep(name = "rules_celix", version = "0.4.0")
local_path_override(
    module_name = "rules_celix",
    path = "../rules_celix",          # path to this repository
)

# or, for a git pin:
# git_override(
#     module_name = "rules_celix",
#     remote = "https://github.com/<you>/rules_celix.git",
#     commit = "<commit-sha>",
# )

# The `celix` framework module is provided transitively by rules_celix, but
# the git_override in rules_celix's own MODULE.bazel is root-module-only:
# pre-BCR, each consumer root adds its own override for `celix` (which also
# lets you pick a different Celix version/commit).
bazel_dep(name = "celix", version = "2.4.0")
git_override(
    module_name = "celix",
    remote = "https://github.com/softyo/celix-bazel.git",
    commit = "8d71f0c14d706c5199fe86bc1329cf860b1939a8",  # the v2.4.0 tag
)
```

Once `celix` lands on the BCR, drop the `git_override` block; the `bazel_dep` then resolves from the registry.

## 2. Write a bundle

```python
# BUILD.bazel
load("@rules_celix//celix:defs.bzl", "celix_bundle")
load("@rules_cc//cc:defs.bzl", "cc_shared_library")

cc_shared_library(
    name = "hello_activator",
    srcs = ["hello_activator.c"],
    deps = [
        # Your Celix framework target, e.g.:
        # "@celix//:framework",
    ],
)

celix_bundle(
    name = "hello_bundle",
    activator = ":hello_activator",
    symbolic_name = "com.example.hello",
    version = "1.0.0",
    private_libs = [":other_lib"],   # optional extra .so/.dylib files
    resources = [":resource_files"], # optional filegroup
    description = "Hello world bundle",  # optional, emitted when non-empty
    group = "com.example",               # optional, emitted when non-empty
    filename = "hello",                  # optional output zip base name (defaults to name)
)
```

Minimal C activator (using Celix’s convenience macro):

```c
// hello_activator.c
#include <stdio.h>
#include <celix_bundle_activator.h>

typedef struct activator_data {
    /* empty */
} activator_data_t;

static celix_status_t activator_start(activator_data_t *data, celix_bundle_context_t *ctx) {
    printf("Hello from bundle id %li\n", celix_bundleContext_getBundleId(ctx));
    return CELIX_SUCCESS;
}

static celix_status_t activator_stop(activator_data_t *data, celix_bundle_context_t *ctx) {
    printf("Goodbye from bundle id %li\n", celix_bundleContext_getBundleId(ctx));
    return CELIX_SUCCESS;
}

CELIX_GEN_BUNDLE_ACTIVATOR(activator_data_t, activator_start, activator_stop)
```

For the common case (a single activator source file) you can skip the explicit `cc_shared_library` and use a convenience macro instead: see [bundles.md](bundles.md#convenience-macros).

## 3. Build

```bash
./bazelw build //:hello_bundle
# → bazel-bin/hello_bundle.zip   (valid Celix bundle)
```

You can install the resulting zip into a Celix container and start it via the Celix shell.
The container can be built with Celix's CMake tooling or the [celix_container](containers.md) rule.

## Next steps

- [bundles.md](bundles.md): all `celix_bundle` attributes, the convenience macros, and targeting Celix 3.x
- [containers.md](containers.md): assemble bundles into a runnable container
- [api.md](api.md): the full public API surface
