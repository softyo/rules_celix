# hello_c (C Celix bundle example)

This example builds a real Apache Celix bundle from a C activator.
It links against `@celix//:framework`, the headers-only target of the released **`celix` Bazel module** (`celix@2.4.0`, resolved transitively through `rules_celix`).
There is no system Celix, no CMake.

This example is part of the CI `build_test` matrix and is built on both **Linux** (`ubuntu-latest`) and **macOS** (`macos-latest`).
A regression in the real-Celix path (or in `.dylib` packaging) is caught automatically.

## Celix framework

The framework comes from the `celix` Bazel module, pinned to **Apache Celix 2.4.0** (`bazel_dep(celix, 2.4.0)` + a root-module `git_override` on the `v2.4.0` tag's commit; pre-BCR, see `MODULE.bazel`).
The module exposes the framework-package convention at its root package:

- `@celix//:framework`: the headers-only target for bundle activators.
- `@celix//:framework_static`: the full static framework archive, embedded by the `celix_container` runner.

A 3.x pin would switch Celix to its JSON manifest format, which is out of scope for this example (see the ruleset's `//celix:default_runtime`).
zlib and libzip (Celix 2.4.0's native prerequisites) are vendored inside the `celix` module itself.

## Load path

The activator includes the Celix C API via the framework's exported includes:

```c
#include <celix_bundle_activator.h>   // CELIX_GEN_BUNDLE_ACTIVATOR
```

Only the public load path is used in the BUILD file:

```python
load("//celix:defs.bzl", "celix_c_bundle")

celix_c_bundle(
    name = "hello_bundle",
    srcs = ["src/hello_activator.c"],
    symbolic_name = "org.example.hello",
    version = "1.0.0",
    bundle_name = "Hello World Bundle",
)
```

## Building

```
bazel build @celix//:framework
bazel build //examples/hello_c:hello_bundle
```

The resulting `bazel-bin/examples/hello_c/hello_bundle.zip` is a valid Celix bundle.
Its first entry is `META-INF/MANIFEST.MF` (carrying `Bundle-SymbolicName: org.example.hello`).
It is followed by `libhello_bundle_activator.so` (`.dylib` on macOS).
Verify with:

```
unzip -l bazel-bin/examples/hello_c/hello_bundle.zip
```

## How it works

The activator implements the Celix C bundle-activator contract.
The `activator_start` / `activator_stop` callbacks receive the bundle context and print a hello / goodbye message.
`CELIX_GEN_BUNDLE_ACTIVATOR` generates the required C entry points (`celix_bundleActivator_create/start/stop/destroy`) for the Celix framework to invoke.

The C++ twin of this example lives at [`examples/hello_cxx`](../hello_cxx/).
