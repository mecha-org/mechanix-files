// Copyright 2021 Sony Corporation. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <cstdlib>
#include <cstring>
#include <iostream>
#include <memory>
#include <string>
#include <vector>

#include "flutter_embedder_options.h"
#include "flutter_window.h"

namespace {

// Short runner options that take their value as the next argument
// (see flutter_embedder_options.h), e.g. "-s 1".
constexpr char kShortOptionsWithValue[] = "brxstwha";

// Splits argv into runner options and the files to open: the `%U` URIs
// (or paths) a launcher appends from the .desktop file's Exec line, which
// the runner's option parser would reject.
void SplitArguments(int argc,
                    char** argv,
                    std::vector<char*>& runner_args,
                    std::vector<std::string>& files) {
  runner_args.push_back(argv[0]);
  for (int i = 1; i < argc; ++i) {
    const std::string arg(argv[i]);
    if (arg.size() > 1 && arg[0] == '-') {
      runner_args.push_back(argv[i]);
      const bool is_short = arg[1] != '-';
      if (is_short && i + 1 < argc &&
          std::strchr(kShortOptionsWithValue, arg.back()) != nullptr) {
        runner_args.push_back(argv[++i]);
      }
    } else {
      files.push_back(arg);
    }
  }
}

}  // namespace

int main(int argc, char** argv) {
  std::vector<char*> runner_args;
  std::vector<std::string> files;
  SplitArguments(argc, argv, runner_args, files);

  FlutterEmbedderOptions options;
  if (!options.Parse(static_cast<int>(runner_args.size()),
                     runner_args.data())) {
    return 0;
  }

  // Creates the Flutter project.
  const auto bundle_path = options.BundlePath();
  const std::wstring fl_path(bundle_path.begin(), bundle_path.end());
  flutter::DartProject project(fl_path);
  project.set_dart_entrypoint_arguments(std::vector<std::string>());

  // flutter-elinux's generated entrypoint (elinux/flutter/main.dart) calls
  // the app's main() without arguments, so hand the file to open to Dart
  // through the environment instead (read in lib/main.dart).
  if (!files.empty()) {
    setenv("MECHANIX_FILES_OPEN_PATH", files.front().c_str(), 1);
  }

  flutter::FlutterViewController::ViewProperties view_properties = {};
  view_properties.width = 393;
  view_properties.height = 451;
  view_properties.view_mode = options.WindowViewMode();
  view_properties.view_rotation = options.WindowRotation();
  view_properties.title = options.WindowTitle();
  view_properties.app_id = options.WindowAppID();
  view_properties.use_mouse_cursor = options.IsUseMouseCursor();
  view_properties.use_onscreen_keyboard = options.IsUseOnscreenKeyboard();
  view_properties.use_window_decoration = options.IsUseWindowDecoraation();
  view_properties.text_scale_factor = options.TextScaleFactor();
  view_properties.enable_high_contrast = options.EnableHighContrast();
  view_properties.force_scale_factor = options.IsForceScaleFactor();
  view_properties.scale_factor = options.ScaleFactor();
  view_properties.enable_vsync = options.EnableVsync();

  // The Flutter instance hosted by this window.
  FlutterWindow window(view_properties, project);
  if (!window.OnCreate()) {
    return 0;
  }
  window.Run();
  window.OnDestroy();

  return 0;
}
