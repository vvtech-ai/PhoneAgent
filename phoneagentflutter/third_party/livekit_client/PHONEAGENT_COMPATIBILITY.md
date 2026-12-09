# LiveKit 2.4.6 Dart compatibility copy

Source: https://pub.dev/api/archives/livekit_client-2.4.6.tar.gz
Archive SHA256: 54ef0bfd703be4a8a8ea7aa83bf1eb397788704047c0a32d58739003ec38d6c3
License and upstream NOTICE are retained. Application dependency uses this exact source version via a normal path dependency, without dependency_overrides or shared pub-cache edits.

The only source change is PHONEAGENT.patch: capture non-null video publish options before suspension inside negotiate(). The existing default fallback and outer logic already guarantee this value. All APIs, defaults, call order and native source files remain byte-identical. This fixes the Dart 3.13 compiler error at the five subsequent option reads. Published 2.4.7/8/9 still contain this closure; later releases require a broader WebRTC upgrade, which is outside this task.

Examples, upstream tests, release scripts and bootstrap helpers are omitted. All runtime directories, shared Swift sources, LICENSE/NOTICE and package metadata remain. No Flutter or vendor native binary is modified. SOURCE_MANIFEST.json records original and effective hashes for every included upstream file. Verify with python3 -B tool/verify_livekit_compatibility.py from the repository root. Reassess/remove this copy only in a separately evaluated media dependency upgrade, with real audio regression.
