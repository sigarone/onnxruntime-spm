// swift-tools-version: 5.9

// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License.
//
// Swift package for ONNX Runtime 1.32.0 on iOS.
//
// The Objective-C bindings in objectivec/ are taken from the v1.32.0 source tag of microsoft/onnxruntime.
// The binary target is built from the same tag by the workflow .github/workflows/build-ort-ios.yml of this
// repository (CoreML and XNNPACK execution providers, telemetry compiled out, deployment target 16.0) and published
// as a release asset together with its SHA-256 and a build provenance attestation.

import PackageDescription
import class Foundation.ProcessInfo

let package = Package(
    name: "onnxruntime",
    platforms: [.iOS(.v16),
                .macOS(.v14)],
    products: [
        .library(name: "onnxruntime",
                 type: .static,
                 targets: ["OnnxRuntimeBindings"]),
    ],
    dependencies: [],
    targets: [
        .target(name: "OnnxRuntimeBindings",
                dependencies: ["onnxruntime"],
                path: "objectivec",
                exclude: ["ReadMe.md", "format_objc.sh", "test", "docs",
                            "ort_checkpoint.mm",
                            "ort_checkpoint_internal.h",
                            "ort_training_session_internal.h",
                            "ort_training_session.mm",
                            "include/ort_checkpoint.h",
                            "include/ort_training_session.h",
                            "include/onnxruntime_training.h"],
                cxxSettings: [
                    .define("SPM_BUILD"),
                ]),
        .testTarget(name: "OnnxRuntimeBindingsTests",
                    dependencies: ["OnnxRuntimeBindings"],
                    path: "swift/OnnxRuntimeBindingsTests",
                    resources: [
                        .copy("Resources/single_add.basic.ort")
                    ]),
    ],
    cxxLanguageStandard: .cxx17
)

// The ORT C/C++ pod archive as a binary target.
//
// - Default: the released archive and its checksum.
// - ORT_POD_LOCAL_PATH (relative to Package.swift): a local pod archive, to test a build that is not released yet.
if let pod_archive_path = ProcessInfo.processInfo.environment["ORT_POD_LOCAL_PATH"] {
    package.targets.append(Target.binaryTarget(name: "onnxruntime", path: pod_archive_path))
} else {
    package.targets.append(
       Target.binaryTarget(name: "onnxruntime",
                           url: "https://github.com/sigarone/onnxruntime-spm/releases/download/1.32.0-binaries/pod-onnxruntime-1.32.0.zip",
                           // SHA256 checksum
                           checksum: "b2ab191ed763fee742bb1d7e310f20a7c26b146439f919e97bc054c5f6cf9151")
    )
}
