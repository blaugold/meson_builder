import 'dart:io';

import 'package:glob/glob.dart';
import 'package:logging/logging.dart';
import 'package:native_assets_cli/native_assets_cli.dart';
import 'package:path/path.dart' as p;

import 'run_process.dart';

class MesonBuilder {
  MesonBuilder.library({
    required this.assetId,
    required this.project,
    required this.target,
    this.options = const {},
    this.excludeFromDependencies = const [],
    this.dartBuildFiles = const ['build.dart'],
  });

  final String? assetId;
  final String project;
  final String target;
  final Map<String, String> options;
  final List<String> excludeFromDependencies;
  final List<String> dartBuildFiles;

  Future<void> run({
    required BuildConfig buildConfig,
    required BuildOutput buildOutput,
    required Logger? logger,
  }) async {
    // TODO: Support subdirectory targets
    // TODO: Support cross compilation

    final mesonToolUri = Uri.parse('meson');
    final packageRoot = buildConfig.packageRoot;
    final outDirectoryUri = buildConfig.outDir;
    final projectUri = packageRoot.resolve(project);
    final projectFilePath = projectUri.toFilePath();
    final (path: targetPath, name: targetName) = _parseMesonTarget(target);
    final libUri = outDirectoryUri
        .resolve(targetPath == null ? './' : '$targetPath/')
        .resolve(buildConfig.targetOs.mesonNinjaDylibFileName(targetName));
    final dartBuildFiles = [
      for (final source in this.dartBuildFiles) packageRoot.resolve(source),
    ];

    switch (buildConfig.targetOs) {
      case OS.macOS:
      case OS.linux:
      case OS.windows:
        break;
      // TODO: Support other OSes
      case OS.iOS:
      case OS.android:
      case OS.fuchsia:
      default:
        throw UnimplementedError(
          'MesonBuilder does not yet support ${buildConfig.targetOs}.',
        );
    }

    if (!buildConfig.dryRun) {
      if (buildConfig.target != Target.current) {
        throw UnimplementedError(
          'MesonBuilder does not yet support cross compilation.',
        );
      }

      final outDirectory = Directory.fromUri(outDirectoryUri);
      if (outDirectory.existsSync()) {
        // Ensure we start with a clean build.
        await outDirectory.delete(recursive: true);
      }
      await outDirectory.create(recursive: true);

      final options = {
        ...this.options,
        // TODO: Use the Visual Studio backend on Windows
        'backend': 'ninja',
        'buildtype':
            buildConfig.buildMode == BuildMode.release ? 'release' : 'debug',
      };

      // Configure the build.
      await runProcess(
        executable: mesonToolUri,
        arguments: [
          'setup',
          for (final MapEntry(key: name, :value) in options.entries)
            '-D$name=$value',
          outDirectoryUri.toFilePath(),
        ],
        throwOnUnexpectedExitCode: true,
        workingDirectory: projectUri,
        logger: logger,
      );

      // Run the build.
      await runProcess(
        executable: mesonToolUri,
        arguments: [
          'compile',
          '-C',
          outDirectoryUri.toFilePath(),
          target,
        ],
        throwOnUnexpectedExitCode: true,
        workingDirectory: projectUri,
        logger: logger,
      );
    }

    final targets = [
      if (!buildConfig.dryRun)
        buildConfig.target
      else
        for (final target in Target.values)
          if (target.os == buildConfig.targetOs) target
    ];
    for (final target in targets) {
      buildOutput.assets.add(Asset(
        id: assetId!,
        // TODO: Respect link preference
        linkMode: LinkMode.dynamic,
        target: target,
        path: AssetAbsolutePath(libUri),
      ));
    }

    if (!buildConfig.dryRun) {
      final excludeGlobs = excludeFromDependencies.map((pattern) {
        return Glob(pattern, context: p.Context(current: projectFilePath));
      });

      final projectFiles = await Directory(projectFilePath)
          .list(recursive: true)
          .where((entry) => entry is File)
          .map((file) => file.uri)
          .where((uri) =>
              !excludeGlobs.any((glob) => glob.matches(uri.toFilePath())))
          .toList();

      buildOutput.dependencies.dependencies.addAll(projectFiles);
      buildOutput.dependencies.dependencies.addAll(dartBuildFiles);
    }
  }
}

extension on OS {
  String mesonNinjaDylibFileName(String target) {
    return switch (this) {
      // When using the Ninja backend Meson uses the the lib prefix even for
      // shared libraries on Windows.
      OS.windows => 'lib$target.dll',
      _ => dylibFileName(target),
    };
  }
}

({String? path, String name}) _parseMesonTarget(String target) {
  final parts = target.split('/');
  if (parts.length >= 2) {
    return (
      path: parts.sublist(0, parts.length - 1).join('/'),
      name: parts.last
    );
  } else {
    return (path: null, name: target);
  }
}
