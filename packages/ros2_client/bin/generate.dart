// Generates Dart message classes from ROS 2 interface definitions.
//
//   dart run ros2_client:generate --out lib/msgs sensor_msgs geometry_msgs
//   dart run ros2_client:generate --out lib/msgs --search ~/ws/src my_msgs
//   dart run ros2_client:generate --out lib/msgs --from-robot ws://robot:9090
//
// Offline, packages are located in --search roots or in the sourced ROS
// installation via AMENT_PREFIX_PATH / ROS_DISTRO. Online, definitions come
// from the robot's own rosapi node and no ROS install is needed at all.
import 'dart:io';

import 'package:ros2_client/ros2_client.dart';
import 'package:ros2_client/src/codegen/bundled_types.dart';
import 'package:ros2_client/src/codegen/cbor_safety.dart';
import 'package:ros2_client/src/codegen/interface_def.dart';
import 'package:ros2_client/src/codegen/interface_parser.dart';
import 'package:ros2_client/src/codegen/library_writer.dart';
import 'package:ros2_client/src/codegen/typedef_harvest.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
    _usage();
    exit(args.isEmpty ? 64 : 0);
  }

  var outDir = 'lib/generated';
  final searchRoots = <String>[];
  final packages = <String>[];
  Uri? robot;
  var useBundled = true;

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--out' || '-o':
        outDir = args[++i];
      case '--search' || '-s':
        searchRoots.add(args[++i]);
      case '--no-bundled':
        useBundled = false;
      case '--from-robot' || '-r':
        robot = Uri.tryParse(args[++i]);
        if (robot == null || !robot.hasScheme) {
          stderr.writeln('--from-robot needs a URI, e.g. ws://robot:9090');
          exit(64);
        }
      default:
        if (args[i].startsWith('-')) {
          stderr.writeln('Unknown option: ${args[i]}');
          exit(64);
        }
        packages.add(args[i]);
    }
  }

  if (robot != null) {
    exit(await _generateFromRobot(robot, packages, outDir, useBundled));
  }

  searchRoots.addAll(_rosSearchRoots());
  if (searchRoots.isEmpty) {
    stderr
        .writeln('No search roots. Source your ROS install, or pass --search.');
    exit(69);
  }

  final output = Directory(outDir)..createSync(recursive: true);
  var totalMessages = 0;
  var totalFailures = 0;

  // A message may reference a type from a package the user did not ask for
  // (action_msgs needs unique_identifier_msgs/UUID, for example). Generating
  // only the requested packages produces code that does not compile, so the
  // queue grows as dependencies are discovered.
  final queue = <String>[...packages];
  final done = <String>{};
  final generated = <String>[];

  /// Where each package's definitions were actually read from.
  final sources = <String, String>{};

  /// Fully qualified type names actually emitted, and those referenced.
  // Bundled types count as available: they are provided by the client rather
  // than generated, so referencing one is not a missing definition.
  final allTypes = <String>{if (useBundled) ...BundledTypes.dartNames.keys};
  final emitted = <String, Set<String>>{};

  // Written only once every package is parsed: whether a codec is CBOR-safe
  // depends on types nested from other packages (see CborSafety).
  final pending = <({
    String package,
    List<MessageDef> messages,
    List<ServiceDef> services,
    List<ActionDef> actions,
  })>[];

  while (queue.isNotEmpty) {
    final package = queue.removeAt(0);
    if (!done.add(package)) continue;
    final dir = _findPackage(package, searchRoots);
    if (dir == null) {
      stderr.writeln('!  $package: not found in ${searchRoots.join(', ')}');
      totalFailures++;
      continue;
    }
    // Provenance, not decoration. A sourced workspace puts its own overlays
    // ahead of the distro install on AMENT_PREFIX_PATH, so a package can
    // silently resolve to a private fork -- which is how unpublishable code
    // ends up inside a package you intend to publish.
    sources[package] = dir.path;

    final messages = <MessageDef>[];
    for (final file in _interfaceFiles(dir, 'msg', '.msg')) {
      final name = file.uri.pathSegments.last.replaceAll('.msg', '');
      try {
        messages.add(InterfaceParser.parseMessage(
          file.readAsStringSync(),
          package: package,
          name: name,
        ));
      } on InterfaceParseException catch (e) {
        stderr.writeln('!  $e');
        totalFailures++;
      }
    }

    final services = <ServiceDef>[];
    for (final file in _interfaceFiles(dir, 'srv', '.srv')) {
      final name = file.uri.pathSegments.last.replaceAll('.srv', '');
      try {
        services.add(InterfaceParser.parseService(
          file.readAsStringSync(),
          package: package,
          name: name,
        ));
      } on InterfaceParseException catch (e) {
        stderr.writeln('!  $e');
        totalFailures++;
      }
    }

    final actions = <ActionDef>[];
    for (final file in _interfaceFiles(dir, 'action', '.action')) {
      final name = file.uri.pathSegments.last.replaceAll('.action', '');
      try {
        actions.add(InterfaceParser.parseAction(
          file.readAsStringSync(),
          package: package,
          name: name,
        ));
      } on InterfaceParseException catch (e) {
        stderr.writeln('!  $e');
        totalFailures++;
      }
    }

    if (messages.isEmpty && services.isEmpty && actions.isEmpty) {
      stderr.writeln('!  $package: no .msg, .srv or .action files under '
          '${dir.path}');
      continue;
    }

    final writer = LibraryWriter(
      package: package,
      messages: messages,
      services: services,
      actions: actions,
      useBundled: useBundled,
    );
    if (writer.isEmpty) {
      stdout.writeln('   $package: entirely provided by ros2_client, skipped');
      continue;
    }
    final target = File('$outDir/$package.dart');
    pending.add((
      package: package,
      messages: messages,
      services: services,
      actions: actions,
    ));
    totalMessages += writer.emittedMessageCount;
    generated.add(package);

    for (final message in messages) {
      allTypes.add('$package/${message.name}');
    }
    for (final service in services) {
      allTypes.add('$package/${service.request.name}');
      allTypes.add('$package/${service.response.name}');
    }
    for (final action in actions) {
      allTypes.add('$package/${action.goal.name}');
      allTypes.add('$package/${action.result.name}');
      allTypes.add('$package/${action.feedback.name}');
    }
    emitted[package] = writer.referencedTypes;

    final summary = [
      '${writer.emittedMessageCount} messages',
      if (services.isNotEmpty) '${services.length} services',
      if (actions.isNotEmpty) '${actions.length} actions',
    ].join(', ');

    final deps = writer.referencedPackages.where((d) => !done.contains(d));
    if (deps.isNotEmpty) {
      stdout.writeln('   ${target.path}  ($summary)'
          '  -> pulling in ${deps.join(', ')}');
      queue.addAll(deps);
    } else {
      stdout.writeln('   ${target.path}  ($summary)');
    }
  }

  final byteTypes = CborSafety.byteTypes([
    for (final p in pending) ...[
      ...p.messages,
      for (final s in p.services) ...[s.request, s.response],
      for (final a in p.actions) ...[a.goal, a.result, a.feedback],
    ],
  ]);
  for (final p in pending) {
    File('$outDir/${p.package}.dart').writeAsStringSync(LibraryWriter(
      package: p.package,
      messages: p.messages,
      services: p.services,
      actions: p.actions,
      useBundled: useBundled,
      byteTypes: byteTypes,
    ).write());
  }

  generated.sort();
  _writeBarrel(output, generated);

  // A field can reference a type that has no .msg file -- ROS also allows
  // .idl definitions, which this generator does not read. Without this check
  // generation "succeeds" and the output simply fails to compile.
  final missing = <String>{};
  for (final entry in emitted.entries) {
    for (final type in entry.value) {
      if (!allTypes.contains(type)) missing.add('${entry.key}: $type');
    }
  }
  if (missing.isNotEmpty) {
    stderr.writeln('\n!  Referenced types with no .msg definition '
        '(likely .idl-only, which is not supported):');
    for (final item in missing) {
      stderr.writeln('!    $item');
    }
    stderr.writeln('!  The generated code will not compile until these are '
        'removed or provided.');
    totalFailures++;
  }

  final roots = <String>{
    for (final path in sources.values) _rootOf(path),
  }.toList()
    ..sort();
  if (roots.length > 1) {
    // Worth calling out: a mix means some packages came from a workspace
    // overlay and some from the distro install.
    stdout.writeln('\nDefinitions read from ${roots.length} roots:');
    for (final root in roots) {
      final from = sources.entries
          .where((e) => _rootOf(e.value) == root)
          .map((e) => e.key)
          .toList()
        ..sort();
      stdout.writeln('   $root  (${from.join(', ')})');
    }
  } else if (roots.isNotEmpty) {
    stdout.writeln('\nDefinitions read from ${roots.single}');
  }

  stdout.writeln('\nGenerated $totalMessages messages into $outDir'
      '${totalFailures > 0 ? '  ($totalFailures problems)' : ''}');
  stdout.writeln('Run `dart format $outDir` to tidy the output.');
  if (totalFailures > 0) exit(70);
}

/// Generates from a live robot's `rosapi` node, with no ROS install present.
///
/// With no packages named, this generates exactly the interfaces the robot is
/// actually using — the types on its live topics, services and action servers
/// — which is usually what you want and is far smaller than whole packages.
Future<int> _generateFromRobot(
    Uri uri, List<String> packages, String outDir, bool useBundled) async {
  final client = Ros2Client(uri, reconnectPolicy: ReconnectPolicy.none);
  stdout.writeln('Connecting to $uri ...');
  try {
    await client.connect();
  } on Object catch (e) {
    stderr.writeln('!  Could not connect to $uri: $e');
    stderr.writeln('!  Is rosbridge running? '
        'ros2 launch rosbridge_server rosbridge_websocket_launch.xml');
    return 69;
  }

  final harvest = TypedefHarvest();
  var abandoned = false;
  try {
    final wanted = packages.isEmpty
        ? await _typesInUse(client)
        : await _typesInPackages(client, packages);

    if (wanted.isEmpty) {
      stderr.writeln('!  No interfaces found'
          '${packages.isEmpty ? '' : ' for ${packages.join(', ')}'}.');
      return 69;
    }
    stdout.writeln('Fetching ${wanted.length} interface definitions ...');

    final policy = RosapiFailurePolicy();
    for (final type in wanted) {
      final abort = await _harvestType(client, harvest, policy, type);
      if (abort != null) {
        // Stop asking, but keep what was already harvested.
        stderr.writeln('!  Stopping early: $abort');
        abandoned = true;
        break;
      }
    }
  } on Object catch (e) {
    stderr.writeln('!  Introspection failed: $e');
    return 70;
  } finally {
    await client.close();
  }

  final output = Directory(outDir)..createSync(recursive: true);
  final generated = <String>[];
  final allTypes = <String>{if (useBundled) ...BundledTypes.dartNames.keys};
  final referenced = <String, Set<String>>{};
  var emitted = 0;

  final byteTypes = CborSafety.byteTypes([
    for (final package in harvest.packages) ...[
      ...harvest.messagesFor(package),
      for (final s in harvest.servicesFor(package)) ...[s.request, s.response],
      for (final a in harvest.actionsFor(package)) ...[
        a.goal,
        a.result,
        a.feedback
      ],
    ],
  ]);

  for (final package in harvest.packages) {
    final messages = harvest.messagesFor(package);
    final services = harvest.servicesFor(package);
    final actions = harvest.actionsFor(package);
    final writer = LibraryWriter(
      package: package,
      messages: messages,
      services: services,
      actions: actions,
      useBundled: useBundled,
      byteTypes: byteTypes,
    );
    // Everything this package contributed is already in the client.
    if (writer.isEmpty) continue;
    File('$outDir/$package.dart').writeAsStringSync(writer.write());
    generated.add(package);
    referenced[package] = writer.referencedTypes;
    for (final message in messages) {
      allTypes.add('$package/${message.name}');
    }
    for (final service in services) {
      allTypes
        ..add('$package/${service.request.name}')
        ..add('$package/${service.response.name}');
    }
    for (final action in actions) {
      allTypes
        ..add('$package/${action.goal.name}')
        ..add('$package/${action.result.name}')
        ..add('$package/${action.feedback.name}');
    }
    emitted += writer.emittedMessageCount;
    stdout.writeln(
        '   $outDir/$package.dart  (${writer.emittedMessageCount} messages)');
  }

  generated.sort();
  _writeBarrel(output, generated);

  if (harvest.problems.isNotEmpty) {
    stderr.writeln('\n!  ${harvest.problems.length} types could not be '
        'generated:');
    for (final problem in harvest.problems) {
      stderr.writeln('!    $problem');
    }
  }

  // A type rosapi could not describe may still be referenced by one it could,
  // which leaves a library importing a class nobody emitted. Saying so beats
  // handing back output that only fails at `dart analyze`.
  final missing = <String>{};
  for (final entry in referenced.entries) {
    for (final type in entry.value) {
      if (!allTypes.contains(type)) missing.add('${entry.key}: $type');
    }
  }
  if (missing.isNotEmpty) {
    stderr.writeln('\n!  Referenced types that were not generated:');
    for (final item in missing) {
      stderr.writeln('!    $item');
    }
    stderr.writeln('!  These libraries will not compile as they stand. '
        'Regenerate the affected packages from source, naming every package '
        'you need -- an offline run rewrites generated.dart to list only what '
        'that run produced:');
    final affected = missing.map((m) => m.split(':').first).toSet();
    final all = ({...generated, ...affected}.toList()..sort()).join(' ');
    stderr.writeln('!    dart run ros2_client:generate -o $outDir $all');
  }

  stdout.writeln('\nGenerated $emitted messages into $outDir');
  stdout.writeln('Run `dart format $outDir` to tidy the output.');
  return harvest.problems.isEmpty && missing.isEmpty && !abandoned ? 0 : 70;
}

/// Every interface type the robot is currently using.
Future<List<String>> _typesInUse(Ros2Client client) async {
  final types = <String>{};
  for (final topic in await client.listTopics()) {
    if (topic.type.isNotEmpty) types.add(topic.type);
  }
  for (final service in await client.listServices()) {
    final type = await client.serviceType(service);
    if (type != null && !TypedefHarvest.isPlumbingService(type)) {
      types.add(type);
    }
  }
  return types.toList()..sort();
}

/// Every interface the robot knows about, restricted to [packages].
Future<List<String>> _typesInPackages(
    Ros2Client client, List<String> packages) async {
  final wanted = packages.toSet();
  final all = await client.listInterfaces();
  final matched = all
      .where((type) => wanted.contains(type.split('/').first))
      .toList()
    ..sort();

  for (final package in packages) {
    if (!matched.any((type) => type.startsWith('$package/'))) {
      stderr.writeln('!  $package: the robot reports no interfaces for this '
          'package');
    }
  }
  return matched;
}

/// Fetches one interface, routing on the `msg` / `srv` / `action` segment.
/// Harvests one type, returning a reason to abandon the run, or `null`.
Future<String?> _harvestType(Ros2Client client, TypedefHarvest harvest,
    RosapiFailurePolicy policy, String type) async {
  final parts = type.split('/');
  final kind = parts.length > 2 ? parts[parts.length - 2] : 'msg';
  try {
    switch (kind) {
      case 'srv':
        harvest.addService(
          type,
          await client.serviceRequestTypedefs(type),
          await client.serviceResponseTypedefs(type),
        );
      case 'action':
        harvest.addAction(
          type,
          await client.actionGoalTypedefs(type),
          await client.actionResultTypedefs(type),
          await client.actionFeedbackTypedefs(type),
        );
      default:
        harvest.addMessages(await client.messageTypedefs(type));
    }
    policy.onSuccess();
    return null;
  } on Object catch (e) {
    // rosapi raises internally on bounded arrays, bounded strings and
    // wstrings, and on rosbridge 2.0.8 that kills the rosapi node rather than
    // failing one call. The policy decides whether anything is left to ask.
    stderr.writeln('!  $type: $e');
    stderr.writeln('!    rosapi cannot describe types with bounded arrays, '
        'bounded strings or wstrings, and asking can crash the rosapi node '
        'on the robot. Generate this package from source with --search.');
    return policy.onFailure(e);
  }
}

/// Emits a barrel that exports every generated library and registers them all.
void _writeBarrel(Directory output, List<String> packages) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT EDIT BY HAND.')
    ..writeln();
  // Imports, but deliberately no re-exports. ROS packages legitimately reuse
  // type names -- geometry_msgs/Pose and turtlesim/Pose, std_msgs/Bool and
  // example_interfaces/Bool -- and a barrel cannot export both. Import the
  // specific library you need, with a prefix when two collide:
  //
  //   import 'msgs/geometry_msgs.dart';
  //   import 'msgs/turtlesim.dart' as turtlesim;
  for (final package in packages) {
    buffer.writeln("import '$package.dart';");
  }
  buffer
    ..writeln()
    ..writeln('/// Registers every generated message, service and action.')
    ..writeln('///')
    ..writeln(
        '/// Call once at startup, before the first subscribe, advertise,')
    ..writeln('/// service call or action goal. This barrel intentionally does')
    ..writeln('/// not re-export the types: import the individual libraries')
    ..writeln('/// listed below, since ROS packages reuse type names.')
    ..writeln('///');
  for (final package in packages) {
    buffer.writeln("/// * `$package.dart`");
  }
  buffer.writeln('void registerGeneratedMessages() {');
  for (final package in packages) {
    final pascal = package
        .split('_')
        .where((p) => p.isNotEmpty)
        .map((p) => p[0].toUpperCase() + p.substring(1))
        .join();
    buffer.writeln('  register$pascal();');
  }
  buffer.writeln('}');
  File('${output.path}/generated.dart').writeAsStringSync(buffer.toString());
}

/// Search roots derived from a sourced ROS environment.
List<String> _rosSearchRoots() {
  final roots = <String>[];
  final ament = Platform.environment['AMENT_PREFIX_PATH'];
  if (ament != null) {
    for (final prefix in ament.split(':')) {
      if (prefix.isNotEmpty) roots.add('$prefix/share');
    }
  }
  final distro = Platform.environment['ROS_DISTRO'];
  if (distro != null) roots.add('/opt/ros/$distro/share');
  return roots;
}

/// Interface files of one kind inside a package share directory, sorted so
/// generation is deterministic.
List<File> _interfaceFiles(Directory pkg, String subdir, String extension) {
  final dir = Directory('${pkg.path}/$subdir');
  if (!dir.existsSync()) return const [];
  return dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith(extension))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

/// The search root a package directory sits under, for provenance reporting.
String _rootOf(String packagePath) {
  final parent = Directory(packagePath).parent.path;
  return parent.isEmpty ? packagePath : parent;
}

Directory? _findPackage(String package, List<String> roots) {
  for (final root in roots) {
    final candidate = Directory('$root/$package');
    if (candidate.existsSync()) return candidate;
  }
  return null;
}

void _usage() {
  stdout.writeln('''
Generate Dart classes from ROS 2 interface definitions.

Usage:
  dart run ros2_client:generate [options] <package>...

Options:
  -o, --out <dir>      Output directory (default: lib/generated)
  -s, --search <dir>   Extra directory to search for packages; repeatable.
                       Your sourced ROS install is searched automatically.
  -r, --from-robot <uri>
                       Read definitions from a live robot's rosapi node over
                       rosbridge instead of from disk. Needs no ROS install.
                       With no packages named, generates exactly the types the
                       robot is currently using.
      --no-bundled     Emit every type, including the ones ros2_client already
                       provides. Off by default: two classes registering a
                       codec for one ROS type name shadow each other.
  -h, --help           Show this help.

Examples:
  dart run ros2_client:generate -o lib/msgs sensor_msgs nav_msgs
  dart run ros2_client:generate -s ~/ws/install my_robot_msgs
  dart run ros2_client:generate -o lib/msgs -r ws://robot.local:9090
  dart run ros2_client:generate -o lib/msgs -r ws://robot.local:9090 my_msgs

Note: rosapi cannot describe types with bounded arrays (`T[<=N]`) or bounded
strings (`string<=N`) -- it fails on them internally. Generate those packages
from source with --search.
''');
}
