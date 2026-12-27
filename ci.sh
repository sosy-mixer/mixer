#!/usr/bin/env bash
set -euo pipefail
mode="$1"
common=(Model.swift ModelSource.swift ModelTimeline.swift Timeline.swift Archive.swift Direction.swift SoundDesign.swift MotionStudy.swift FrameScan.swift AudioPulse.swift StyleTiming.swift Curation.swift Highlights.swift Planner.swift EditTiming.swift)
flags=(-swift-version 5 -parse-as-library -import-objc-header FrameCore.h)
if [[ "$mode" == tests ]]; then
  swiftc -version
  swiftc -frontend -parse *.swift Tests/*.swift
  swiftc "${flags[@]}" "${common[@]}" Tests/CheckTiming.swift Tests/ModelChecks.swift Tests/CheckCuration.swift Tests/Regression.swift Tests/FeatureChecks.swift Tests/TestSuite.swift -o "$RUNNER_TEMP/checks"
  "$RUNNER_TEMP/checks"
  g++ -std=c++20 -I. Tests/Metrics.cpp -o "$RUNNER_TEMP/core"
  "$RUNNER_TEMP/core"
  echo 'PASS BGRA exposure, duplicate, pan, flash and cut'
elif [[ "$mode" == apple ]]; then
  xcodebuild -version
  xcrun simctl list devices available | grep -m 10 iPhone || true
  xcrun simctl list runtimes | head -20 || true
  CHECK=(xcrun --sdk iphoneos swiftc -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" -target arm64-apple-ios26.0 -swift-version 5 -parse-as-library -whole-module-optimization -typecheck -suppress-warnings)
  "${CHECK[@]}" -module-name EditPulse -application-extension Shared.swift Pulse.swift
  files=()
  for f in *.swift; do if [[ "$f" != Pulse.swift ]]; then files+=("$f"); fi; done
  "${CHECK[@]}" -module-name SosyEditor -D SOSY_LLAMA -import-objc-header NativeCore.h "${files[@]}"
  echo "PASS iPhone arm64 typecheck"
elif [[ "$mode" == render ]]; then
  xcrun --sdk macosx swiftc -target "$(uname -m)-apple-macosx15.0" -O -whole-module-optimization -suppress-warnings "${flags[@]}" "${common[@]}" SoundRender.swift FrameSource.swift CanvasFX.swift Grading.swift Typography.swift Renderer.swift Delivery.swift Tests/PixelChecks.swift Tests/MoreExportChecks.swift Tests/DeliveryChecks.swift -o "$RUNNER_TEMP/render"
  "$RUNNER_TEMP/render"
elif [[ "$mode" == scan ]]; then
  xcrun --sdk macosx swiftc -O -suppress-warnings "${flags[@]}" Model.swift FrameScan.swift AudioPulse.swift Tests/CheckFrames.swift -o "$RUNNER_TEMP/frames"
  "$RUNNER_TEMP/frames"
fi
