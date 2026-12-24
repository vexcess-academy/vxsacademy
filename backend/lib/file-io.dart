import 'dart:io' as IO;
import 'dart:typed_data';
import 'package:path/path.dart' as Path;
import 'dart:convert';

// make sure all items end with a slash
const whitelist = [
    "/frontend/main/",
    "/frontend/sandbox/",
    "/frontend/build/",
    "/lib/",
];

IO.File? resolveProjectFile(String path, {bool elevatedPermissions=false}) {
    String absProjectPath = Path.normalize(IO.Directory.current.absolute.path);
    absProjectPath = absProjectPath.endsWith("/") ? absProjectPath : "${absProjectPath}/";

    final file = IO.File(path);
    final absFilePath = Path.normalize(file.absolute.path);
    // print("Reading: $absFilePath");

    if (absFilePath.startsWith(absProjectPath)) {
        bool approved = false;
        if (elevatedPermissions) {
            approved = true;
        } else {
            final subFilePath = absFilePath.substring(absProjectPath.length - 1); // remove the trailing slash
            for (String pattern in whitelist) {
                if (subFilePath.startsWith(pattern)) {
                    approved = true;
                    break;
                }
            }
        }
        
        if (approved) {
            return file;
        }
        
        print("Permission denied while reading ${absFilePath}");
        return null;
    }

    print("Refused to read file outside of project directory");
    return null;
}

Future<IO.File?> openFile(String path, {bool elevatedPermissions=false}) async {
    return resolveProjectFile(path, elevatedPermissions: elevatedPermissions);
}

Future<Uint8List?> readFile(String path, {bool elevatedPermissions=false}) async {
    final file = resolveProjectFile(path, elevatedPermissions: elevatedPermissions);
    if (file != null && file.existsSync()) {
        return file.readAsBytesSync();
    }
    return null;
}

Future<String?> readFileAsString(String path, {bool elevatedPermissions=false}) async {
    final content = await readFile(path, elevatedPermissions: elevatedPermissions);
    return content != null ? utf8.decode(content) : null;
}

Future<dynamic> readJSON(String path, {bool elevatedPermissions=false}) async {
    final content = await readFileAsString(path, elevatedPermissions: elevatedPermissions);
    return content == null ? null : json.decode(content);
}
