#!/usr/bin/env bash
set -euo pipefail
work="$RUNNER_TEMP/local-model"
mkdir -p "$work/bin" "$work/headers"
fetch(){
  curl -fsSL --proto '=https' --retry 2 --connect-timeout 18 --max-time 250 "$1" -o "$2"
  echo "$3  $2" | sha256sum -c -
}
fetch 'https://github.com/ggml-org/llama.cpp/releases/download/b13735/llama-b13735-bin-ubuntu-x64.tar.gz' "$work/runtime.tgz" 225f8bc8050b5a897390e2d686dff5c61603c1f830351d2c2563855ad09f9dd5
tar -xzf "$work/runtime.tgz" -C "$work/bin" --strip-components=1
curl -fsSL --retry 2 --max-time 130 'https://codeload.github.com/ggml-org/llama.cpp/tar.gz/fd36a77cf9f29abaabf0ab43dbd0667110077e15' | tar -xz -C "$work/headers" --strip-components=1 --wildcards '*/include/*.h'
shopt -s nullglob
echo "C++ bridge compilation"
g++ -std=c++17 -O2 -Wno-deprecated-declarations -I"$work/headers/include" -I"$work/headers/ggml/include" -c LocalEngine.cpp -o "$work/core.o"
lib=$(dirname "$(find "$work/bin" -name 'libllama.so*' | head -1)")
for n in llama ggml ggml-base; do
  if [[ ! -e "$lib/lib$n.so" ]]; then ln -s "$(find "$lib" -name "lib$n.so.*" | head -1)" "$lib/lib$n.so"; fi
done
export LD_LIBRARY_PATH="$lib:${LD_LIBRARY_PATH:-}"
swiftc -swift-version 5 -D SOSY_LLAMA -parse-as-library -import-objc-header NativeCore.h Model.swift Timeline.swift Archive.swift Direction.swift SoundDesign.swift MotionStudy.swift FrameScan.swift AudioPulse.swift StyleTiming.swift Curation.swift Highlights.swift Planner.swift EditTiming.swift ModelSource.swift LocalBridge.swift Tests/RealModel.swift "$work/core.o" -L "$lib" -lllama -lggml -lggml-base -lstdc++ -o "$lib/real-model"
echo "Fetching published Qwen2.5 weights into runner temporary storage."
fetch 'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf?download=true' "$work/weights.gguf" 74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db
stdbuf -oL "$lib/real-model" "$work/weights.gguf"
