# hello_cxx (C++ Celix bundle example)

This example builds a real Apache Celix bundle from a C++ activator.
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

The activator includes the Celix C++ API via the framework's exported includes:

```cpp
#include <celix/BundleActivator.h>   // CELIX_GEN_CXX_BUNDLE_ACTIVATOR
#include <celix/BundleContext.h>     // celix::BundleContext
#include <celix/ServiceRegistration.h>
```

Only the public load path is used in the BUILD file:

```python
load("//celix:defs.bzl", "celix_cpp_bundle")

celix_cpp_bundle(
    name = "hello_bundle",
    symbolic_name = "org.example.hello_cxx",
    srcs = ["src/hello_activator.cc"],
    copts = ["-std=c++17"],
    version = "1.0.0",
    bundle_name = "Hello CXX Bundle",
)
```

The bundle's activator is linked against the header-only `@celix//:framework` target (the `framework = "runtime"` default).
Standalone, its `celix_*` symbols stay undefined in `libhello_bundle_activator.so`.
Inside the runnable [`examples/hello_container`](../hello_container) container, the runner's embedded framework (exported with `--export-dynamic`) satisfies them at dlopen time.
That single-instance resolution is what lets this C++ bundle auto-start.
See the container README for the fix described in issue #13.

On macOS, the `.dylib` is linked with `-Wl,-undefined,dynamic_lookup` (added automatically for runtime-mode activator bundles).
That is the canonical plugin flag.
`ld64` accepts the unresolved `celix_*` symbols at link time, and `dyld` resolves them against the runner's exported framework at dlopen time.

## Building

```
bazel build @celix//:framework
bazel build //examples/hello_cxx:hello_bundle
```

The resulting `bazel-bin/examples/hello_cxx/hello_bundle.zip` is a valid Celix bundle.
Its first entry is `META-INF/MANIFEST.MF` (carrying `Bundle-SymbolicName: org.example.hello_cxx`).
It is followed by `libhello_bundle_activator.so` (`.dylib` on macOS).
Verify with:

```
unzip -l bazel-bin/examples/hello_cxx/hello_bundle.zip
```

The C twin of this example lives at [`examples/hello_c`](../hello_c/).

## How it works

The activator implements `celix::BundleActivator` as an RAII object.
The constructor (which receives a `std::shared_ptr<celix::BundleContext>`) acts as the bundle `Start` hook and registers a `Greeter` service.
The destructor is the `Stop` hook and releases the service registration.
`CELIX_GEN_CXX_BUNDLE_ACTIVATOR` generates the required C entry points (`celix_bundleActivator_create/start/stop/destroy`) for the Celix framework to invoke.
