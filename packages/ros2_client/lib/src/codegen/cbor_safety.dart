import 'interface_def.dart';
import 'interface_parser.dart';

/// Which message types rosbridge cannot send in CBOR.
///
/// rosbridge 2.7.1 (Jazzy) and 4.2.1 (Lyrical) drop every message containing
/// a `byte` field when CBOR is asked for, logging the failure only on the
/// robot; `diagnostic_msgs/DiagnosticArray` is the common case. A type is
/// affected if a `byte` appears anywhere in it, in a nested message too, so
/// this needs every definition of a generation run at once.
abstract final class CborSafety {
  /// The `package/Name` of every message in [messages] that holds a `byte`
  /// field, directly or in a nested message. Types not in [messages], such as
  /// those `ros2_client` bundles, are taken to hold none; none of them do.
  static Set<String> byteTypes(Iterable<MessageDef> messages) {
    final byName = {for (final m in messages) '${m.package}/${m.name}': m};
    final affected = <String>{};
    final visiting = <String>{};

    bool holdsByte(String name) {
      if (affected.contains(name)) return true;
      final message = byName[name];
      if (message == null || !visiting.add(name)) return false;
      final result = message.fields.any((f) =>
          f.type == 'byte' ||
          (!InterfaceParser.primitives.contains(f.type) &&
              holdsByte(qualify(f.type, message.package))));
      visiting.remove(name);
      if (result) affected.add(name);
      return result;
    }

    byName.keys.forEach(holdsByte);
    return affected;
  }

  /// A field's type as `package/Name`, as `.msg` files resolve it: a bare
  /// `Header` is `std_msgs/Header`, any other bare name is [package]'s own.
  static String qualify(String type, String package) {
    if (type.contains('/')) {
      final parts = type.split('/');
      return '${parts.first}/${parts.last}';
    }
    return type == 'Header' ? 'std_msgs/Header' : '$package/$type';
  }
}
