load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# Mirrors the shape of the neighbouring Telegram submodules: one swift_library
# per module, explicit visibility, no glob across tests.
swift_library(
    name = "SkirzUI",
    module_name = "SkirzUI",
    srcs = glob([
        "Sources/*.swift",
    ]),
    copts = [],
    visibility = ["//visibility:public"],
)
