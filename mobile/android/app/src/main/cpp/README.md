# Android pose acceleration

The optional ARM64 JNI library uses ncnn-20260113-android-vulkan (archive SHA256 41944630a7b305b190e7caea4b405bc6d103c6383dc4988e9e85616058e3cccd), Android NDK 28.2.13676358 and the assets shipped alongside pose.onnx. The CPU path uses ONNX Runtime.

Rebuild from mobile in PowerShell with ANDROID_HOME set and the unpacked ncnn directory in NCNN_ROOT.

```powershell
$lib="$env:NCNN_ROOT/arm64-v8a"
$dest='android/app/src/main/jniLibs/arm64-v8a'
& "$env:ANDROID_HOME/ndk/28.2.13676358/toolchains/llvm/prebuilt/windows-x86_64/bin/clang++.exe" --target=aarch64-linux-android26 -O3 -fPIC -std=c++17 -shared -static-libstdc++ -fopenmp -static-openmp -I"$lib/include/ncnn" android/app/src/main/cpp/pose_gpu.cpp -L"$lib/lib" -lncnn -lglslang -lSPIRV -lglslang-default-resource-limits -landroid -ljnigraphics -llog -ldl "-Wl,-s,--no-undefined" -o "$dest/librally_gpu.so"
```

To regenerate the model, copy pose.onnx to rally.onnx and run pnnx rally.onnx 'inputshape=[1,3,640,640]' fp16=0. Before replacing assets, verify raw box, class and keypoint blob names (306, 337, 356), shapes and stride order against pose_gpu.cpp. They depend on the converter and model.

For the debug benchmark, place the 300-frame 20261209_195505 clip in the app cache as rally_speed.mp4. Run flutter run -t test/pose_benchmark.dart on the device and filter logcat for RALLY_SPEED. The default compares CPU 640 and CPU 480 (FP16 convolution storage, FP32 computation) with prefetch. Use --dart-define=COMPARE_PIPELINE=true for sequential versus parallel MediaCodec. readWait measures time waiting on the analysis worker, excluding overlapped work. Use --dart-define=COMPARE_READER=true for retriever versus sequential MediaCodec. Add --dart-define=COMPARE_GPU=true to compare GPU and CPU with the retriever. Times are milliseconds and diff is mean court coordinate distance in meters relative to the first run. Reinstall the normal main.dart app after benchmarking. The two warm-up samples and model creation are outside total time. Compare both and missing before interpreting timing.
