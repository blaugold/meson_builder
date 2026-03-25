import 'package:logging/logging.dart';
import 'package:meson_builder/meson_builder.dart';
import 'package:native_assets_cli/native_assets_cli.dart';

void main(List<String> args) async {
  final buildConfig = await BuildConfig.fromArgs(args);
  final buildOutput = BuildOutput();

  final builder = MesonBuilder.library(
    assetId: 'package:add_lib/add_lib.dart',
    project: 'meson_project',
    target: 'add',
  );
  await builder.run(
    buildConfig: buildConfig,
    buildOutput: buildOutput,
    logger: Logger('')
      ..level = Level.ALL
      ..onRecord.listen((record) => print(record.message)),
  );

  await buildOutput.writeToFile(outDir: buildConfig.outDir);
}
