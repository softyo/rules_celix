# Copyright 2026 SOFTYONARY SL
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

"""celix_bundle macro — packs a cc_shared_library into a Celix OSGi bundle.

Generates a `.zip` archive containing `META-INF/MANIFEST.MF` and the activator shared library,
ready to be loaded by an Apache Celix container.

Example:

    load("@rules_celix//celix:defs.bzl", "celix_bundle")

    celix_bundle(
        name = "hello_bundle",
        activator = ":hello_lib",
        symbolic_name = "org.example.hello",
    )

Bundles may also carry private libraries, resources, custom manifest headers, and metadata:

    celix_bundle(
        name = "hello_bundle",
        activator = ":hello_lib",
        symbolic_name = "org.example.hello",
        private_libs = [":helper_lib"],
        resources = [":resource_files"],
        description = "Example bundle",
        group = "org.example",
        filename = "hello",
    )
"""

load("//celix/internal:bundle_impl.bzl", _celix_bundle_impl = "celix_bundle_impl")
load(
    "//celix/internal:cc.bzl",
    _create_activator_shared_library = "create_activator_shared_library",
)

def _deny_empty_srcs_impl(ctx):
    """Analysis-time guard backing the convenience macros' `srcs` requirement.

    The check lives in a rule (not a load-time `fail()` in the macro) so it
    surfaces during analysis — that is what makes it observable by `analysis_test`
    with `expect_failure = True`.
    """
    fail("%s: requires at least one source file in 'srcs'" % ctx.attr.macro_name)

_deny_empty_srcs = rule(
    implementation = _deny_empty_srcs_impl,
    attrs = {
        "macro_name": attr.string(
            doc = "Name of the caller macro, used in the failure message.",
        ),
    },
)

def _uses_cpp(srcs):
    """Return True if any source file has a C++ extension.

    The container analysis guard needs to know whether a bundle's activator is
    compiled as C++; the simplest reliable hint is the source extension set at
    macro level (the produced .so does not carry its source language).
    """
    cpp_extensions = (".cc", ".cpp", ".cxx", ".c++", ".C", ".cu", ".mm", ".M")
    if not srcs:
        return False
    for src in srcs:
        label = str(src)
        if label.endswith(cpp_extensions):
            return True
    return False

def celix_bundle(
        name,
        symbolic_name,
        activator = None,
        version = "0.0.0",
        bundle_name = "",
        celix = "@rules_celix//celix:default_runtime",
        private_libs = [],
        resources = [],
        headers = {},
        description = "",
        group = "",
        filename = "",
        no_activator = False,
        **kwargs):
    """Macro that creates a Celix bundle (zip) from a C/C++ shared library.

    Args:
        name (str): Unique target name for the resulting bundle.
        symbolic_name (str): OSGi `Bundle-SymbolicName` header value.
        activator (Label, optional): Label of a `cc_shared_library` target containing the
            bundle activator. Required unless `no_activator = True`; ignored when
            `no_activator = True`. When the activator is linked against the headers-only
            framework (the `framework = "runtime"` pattern), its shared library leaves every
            `celix_*` symbol unresolved; on **macOS** the `cc_shared_library` must then be
            linked with `-Wl,-undefined,dynamic_lookup` for ld64 to accept the undefined
            symbols (the `celix_c_bundle` / `celix_cpp_bundle` convenience macros do this
            automatically for their generated activator).
        version (str): Bundle version. Defaults to `"0.0.0"`.
        bundle_name (str): Bundle display name. Defaults to symbolic_name if unset.
        celix (Label): Celix runtime target defining manifest format and conventions.
            Defaults to `@rules_celix//celix:default_runtime` (Celix 2.x OSGi properties).
            Use `celix_runtime(name="v3", celix_version="3.0.0")` for the JSON format.
        private_libs (list of Label): Additional private shared libraries to bundle into the
            zip root. Each may be a `cc_shared_library` target or a plain `.so`/`.dylib`/`.dll`
            file (e.g. from a `filegroup`).
        resources (list of Label): Additional resource files (e.g. a `filegroup`) to bundle,
            preserving their package-relative path so subdirectories are supported.
        headers (dict of str to str): Custom manifest headers. Emitted verbatim as `Key: value`
            lines in the properties manifest, and as top-level string fields in the JSON manifest.
        description (str): OSGi `Bundle-Description` header. Only emitted when non-empty.
        group (str): OSGi `Bundle-Group` header. Only emitted when non-empty.
        filename (str): Output zip base name. Defaults to the target `name`. A trailing `.zip`
            is normalized away before `.zip` is appended.
        no_activator (bool): When True, produce a bundle with no activator library and make
            `activator` optional. Defaults to False.
        **kwargs: Additional attributes forwarded to the underlying rule.
    """
    _celix_bundle_impl(
        name = name,
        activator = activator,
        symbolic_name = symbolic_name,
        version = version,
        bundle_name = bundle_name,
        celix = celix,
        private_libs = private_libs,
        resources = resources,
        headers = headers,
        description = description,
        group = group,
        filename = filename,
        no_activator = no_activator,
        **kwargs
    )

def celix_c_bundle(
        name,
        symbolic_name,
        srcs,
        deps = [],
        copts = [],
        linkopts = [],
        includes = [],
        framework = "runtime",
        framework_package = None,
        version = "0.0.0",
        bundle_name = "",
        celix = "@rules_celix//celix:default_runtime",
        private_libs = [],
        resources = [],
        headers = {},
        description = "",
        group = "",
        filename = "",
        **kwargs):
    """Convenience macro: compile a C activator into a Celix bundle in one call.

    Generates `cc_library(name = <name>_activator_lib, ...)` and
    `cc_shared_library(name = <name>_activator, deps = [":<name>_activator_lib"])`,
    then delegates to `celix_bundle(name = <name>, activator = ":<name>_activator", ...)`.

    Args:
        name (str): Bundle target name (also the prefix for the internal `_activator` targets).
        symbolic_name (str): OSGi `Bundle-SymbolicName`.
        srcs (list of Label): C sources of the activator.
        deps (list of Label): Extra cc_library deps for the activator. The Celix
            framework itself is added automatically by `framework` — do **not**
            also list a framework target here (doing so is redundant for
            "runtime" and would defeat "static"'s single-archive embedding).
        copts (list of str): Compiler options (e.g. `["-DFOO"]`). No C++ standard is forced.
        linkopts (list of str): Linker options.
        includes (list of str): Include paths for the generated cc_library.
        framework (str): Celix framework link mode for the activator. `"runtime"`
            (default) links the headers-only framework and leaves `celix_*`
            unresolved so they bind against the container runner's exported
            framework at dlopen time (required for C++ bundles auto-started by a
            `celix_container`). `"static"` embeds the framework archive for a
            self-contained .so usable outside a runner.
        framework_package (str): Package label string (repo name, optionally
            followed by a package path) of the Celix framework package to link
            the activator against. Defaults to `@celix`, the framework package
            of the released `celix` module. When the `celix` runtime's
            `framework` differs from that default, the SAME `framework_package`
            value must be passed here: the runtime's `framework` drives the
            manifest format and provider bookkeeping, while this macro's
            `framework_package` drives the actual link. The referenced package
            must expose `:framework` and `:framework_static`.
        version (str): Bundle version. Defaults to `"0.0.0"`.
        bundle_name (str): Bundle display name; defaults to symbolic_name in the rule.
        celix (Label): Celix runtime target; defaults to `//celix:default_runtime`.
        private_libs (list of Label): Extra shared libraries bundled at the zip root.
        resources (list of Label): Resource files bundled with their short_path preserved.
        headers (dict of str to str): Custom manifest headers.
        description (str): `Bundle-Description`, emitted when non-empty.
        group (str): `Bundle-Group`, emitted when non-empty.
        filename (str): Output zip base name; defaults to `name`. Trailing `.zip` normalized away.
        **kwargs: Extra attributes forwarded to the generated targets; only cc-agnostic
            attributes every rule accepts (e.g. `tags`, `visibility`, `testonly`) are safe.
            cc-only attributes (e.g. `hdrs`, `defines`, `alwayslink`) are rejected by the
            `celix_bundle` rule; use `celix_bundle` with an explicit `cc_shared_library` when
            you need them.
    """
    if not srcs:
        _deny_empty_srcs(
            name = name,
            macro_name = "celix_c_bundle",
            **kwargs
        )
        return

    activator_name = _create_activator_shared_library(
        name = name,
        srcs = srcs,
        deps = deps,
        copts = copts,
        linkopts = linkopts,
        includes = includes,
        framework = framework,
        framework_package = framework_package if framework_package != None else "@celix",
        **kwargs
    )
    celix_bundle(
        name = name,
        symbolic_name = symbolic_name,
        activator = ":" + activator_name,
        link_mode = framework,
        uses_cpp = _uses_cpp(srcs),
        version = version,
        bundle_name = bundle_name,
        celix = celix,
        private_libs = private_libs,
        resources = resources,
        headers = headers,
        description = description,
        group = group,
        filename = filename,
        **kwargs
    )

def celix_cpp_bundle(
        name,
        symbolic_name,
        srcs,
        deps = [],
        copts = [],
        linkopts = [],
        includes = [],
        framework = "runtime",
        framework_package = None,
        version = "0.0.0",
        bundle_name = "",
        celix = "@rules_celix//celix:default_runtime",
        private_libs = [],
        resources = [],
        headers = {},
        description = "",
        group = "",
        filename = "",
        **kwargs):
    """Convenience macro: compile a C++ activator into a Celix bundle in one call.

    Generates `cc_library(name = <name>_activator_lib, ...)` and
    `cc_shared_library(name = <name>_activator, deps = [":<name>_activator_lib"])`,
    then delegates to `celix_bundle(name = <name>, activator = ":<name>_activator", ...)`.

    Args:
        name (str): Bundle target name (also the prefix for the internal `_activator` targets).
        symbolic_name (str): OSGi `Bundle-SymbolicName`.
        srcs (list of Label): C++ sources of the activator.
        deps (list of Label): Extra cc_library deps for the activator. The Celix
            framework itself is added automatically by `framework` — do **not**
            also list a framework target here (doing so is redundant for
            "runtime" and would defeat "static"'s single-archive embedding).
        copts (list of str): Compiler options (e.g. `["-std=c++17"]`). No C++ standard is forced.
        linkopts (list of str): Linker options.
        includes (list of str): Include paths for the generated cc_library.
        framework (str): Celix framework link mode for the activator. `"runtime"`
            (default) links the headers-only framework and leaves `celix_*`
            unresolved so they bind against the container runner's exported
            framework at dlopen time (required for C++ bundles auto-started by a
            `celix_container` — the default avoids the second-framework-instance
            ODR crash). `"static"` embeds the framework archive for a
            self-contained .so usable outside a runner (a static C++ bundle
            cannot be auto-started inside a `celix_container`; the container
            fails analysis with a clear message).
        framework_package (str): Package label string (repo name, optionally
            followed by a package path) of the Celix framework package to link
            the activator against. Defaults to `@celix`, the framework package
            of the released `celix` module. When the `celix` runtime's
            `framework` differs from that default, the SAME `framework_package`
            value must be passed here: the runtime's `framework` drives the
            manifest format and provider bookkeeping, while this macro's
            `framework_package` drives the actual link. The referenced package
            must expose `:framework` and `:framework_static`.
        version (str): Bundle version. Defaults to `"0.0.0"`.
        bundle_name (str): Bundle display name; defaults to symbolic_name in the rule.
        celix (Label): Celix runtime target; defaults to `//celix:default_runtime`.
        private_libs (list of Label): Extra shared libraries bundled at the zip root.
        resources (list of Label): Resource files bundled with their short_path preserved.
        headers (dict of str to str): Custom manifest headers.
        description (str): `Bundle-Description`, emitted when non-empty.
        group (str): `Bundle-Group`, emitted when non-empty.
        filename (str): Output zip base name; defaults to `name`. Trailing `.zip` normalized away.
        **kwargs: Extra attributes forwarded to the generated targets; only cc-agnostic
            attributes every rule accepts (e.g. `tags`, `visibility`, `testonly`) are safe.
            cc-only attributes (e.g. `hdrs`, `defines`, `alwayslink`) are rejected by the
            `celix_bundle` rule; use `celix_bundle` with an explicit `cc_shared_library` when
            you need them.
    """
    if not srcs:
        _deny_empty_srcs(
            name = name,
            macro_name = "celix_cpp_bundle",
            **kwargs
        )
        return

    activator_name = _create_activator_shared_library(
        name = name,
        srcs = srcs,
        deps = deps,
        copts = copts,
        linkopts = linkopts,
        includes = includes,
        framework = framework,
        framework_package = framework_package if framework_package != None else "@celix",
        **kwargs
    )
    celix_bundle(
        name = name,
        symbolic_name = symbolic_name,
        activator = ":" + activator_name,
        link_mode = framework,
        uses_cpp = _uses_cpp(srcs),
        version = version,
        bundle_name = bundle_name,
        celix = celix,
        private_libs = private_libs,
        resources = resources,
        headers = headers,
        description = description,
        group = group,
        filename = filename,
        **kwargs
    )
