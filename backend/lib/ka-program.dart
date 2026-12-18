import 'dart:convert';
import 'dart:typed_data';

import 'package:bson/bson.dart';

/// Map Khan Academy program type strings to VXS program `type`.
String? mapKaProgramType(String? raw) {
    if (raw == null) return null;
    switch (raw.toUpperCase()) {
        case "WEBPAGE":
            return "webpage";
        case "PJS":
            return "pjs";
        case "PYTHON":
            return "python";
        case "SQL":
            return "sql";
        default:
            return null;
    }
}

String inferKaProgramType(String? rawType, String? code) {
    final mapped = mapKaProgramType(rawType);
    if (mapped != null) return mapped;
    final trimmed = (code ?? "").trimLeft();
    if (trimmed.startsWith("<!")) return "webpage";
    return "pjs";
}

BsonBinary? thumbnailFromSqlite(Object? thumb) {
    if (thumb == null) return null;
    if (thumb is Uint8List) {
        return BsonBinary.from(thumb);
    }
    if (thumb is List<int>) {
        return BsonBinary.from(thumb);
    }
    if (thumb is String) {
        final s = thumb.trim();
        if (s.isEmpty) return null;
        final comma = s.indexOf(",");
        final payload = s.startsWith("data:") && comma != -1 ? s.substring(comma + 1) : s;
        try {
            return BsonBinary.from(base64.decode(payload));
        } catch (_) {
            return null;
        }
    }
    return null;
}

({Map<String, String> files, List<String> fileNames}) buildFilesFromCode(
    String? programType,
    String? code,
) {
    final Map<String, String> programFiles = {};
    final List<String> fileNames = [];
    final c = code ?? "";

    switch (programType) {
        case "webpage":
            fileNames.add("index.html");
            programFiles["index.html"] = c;
            break;
        case "pjs":
            fileNames.add("index.js");
            programFiles["index.js"] = c;
            break;
        case "python":
            try {
                final decoded = json.decode(c.isEmpty ? "{}" : c);
                final pyFiles = decoded is Map ? decoded["files"] : null;
                if (pyFiles is List) {
                    for (final item in pyFiles) {
                        if (item is Map && item["filename"] is String) {
                            final fileName = item["filename"] as String;
                            fileNames.add(fileName);
                            programFiles[fileName] = (item["code"] ?? "").toString();
                        }
                    }
                }
            } catch (_) {}
            break;
        case "sql":
            fileNames.add("main.sql");
            programFiles["main.sql"] = c;
            break;
    }

    return (files: programFiles, fileNames: fileNames);
}

/// Preserve SQLite folds CSV or coerce GraphQL folds to a string.
String foldsToString(dynamic folds) {
    if (folds == null) return "";
    if (folds is String) return folds;
    if (folds is List) return folds.map((e) => e.toString()).join(",");
    return folds.toString();
}

int computeProgramStorageUse(Map<String, String> files, BsonBinary? thumbnail) {
    var size = 0;
    for (final content in files.values) {
        size += content.length;
    }
    if (thumbnail != null) {
        size += thumbnail.byteList.length;
    }
    return size;
}

Map<String, dynamic> normalizeKaProgramDocument(Map<String, dynamic> doc) {
    final filesRaw = doc["files"];
    final Map<String, String> files = {};
    if (filesRaw is Map) {
        for (final entry in filesRaw.entries) {
            files[entry.key.toString()] = (entry.value ?? "").toString();
        }
    }

    List<String> fileNames;
    if (doc["fileNames"] is List && (doc["fileNames"] as List).isNotEmpty) {
        fileNames = (doc["fileNames"] as List).map((e) => e.toString()).toList();
    } else {
        fileNames = files.keys.toList();
    }

    final authorRaw = doc["author"];
    Map<String, dynamic> author = {
        "id": "",
        "username": "",
        "nickname": "",
    };
    if (authorRaw is Map) {
        author = {
            "id": (authorRaw["id"] ?? "").toString(),
            "username": (authorRaw["username"] ?? "").toString(),
            "nickname": (authorRaw["nickname"] ?? "").toString(),
        };
    }

    final normalized = <String, dynamic>{
        "id": doc["id"],
        "title": (doc["title"] ?? "").toString(),
        "type": doc["type"],
        "likes": doc["likes"] is List ? List.from(doc["likes"] as List) : <dynamic>[],
        "forks": doc["forks"] is List ? List.from(doc["forks"] as List) : <dynamic>[],
        "likeCount": doc["likeCount"] ?? 0,
        "forkCount": doc["forkCount"] ?? 0,
        "created": doc["created"],
        "lastSaved": doc["lastSaved"],
        "flags": doc["flags"] is List ? List.from(doc["flags"] as List) : <dynamic>[],
        "width": doc["width"] ?? 400,
        "height": doc["height"] ?? 400,
        "fileNames": fileNames,
        "files": files,
        "folds": foldsToString(doc["folds"]),
        "author": author,
        "parent": doc["parent"],
        "thumbnail": doc["thumbnail"],
        "discussions":
            doc["discussions"] is List ? List.from(doc["discussions"] as List) : <dynamic>[],
    };

    if (doc["storageUse"] is num) {
        normalized["storageUse"] = doc["storageUse"];
    } else {
        final thumb = doc["thumbnail"];
        normalized["storageUse"] = computeProgramStorageUse(
            files,
            thumb is BsonBinary ? thumb : null,
        );
    }

    return normalized;
}

/// Build a VXS-shaped program document from a Khan Academy GraphQL `programById` node.
Map<String, dynamic>? kaProgramFromGraphQL(String kaId, Map<String, dynamic> programJSON) {
    final programType = mapKaProgramType(programJSON["userAuthoredContentType"]?.toString());
    if (programType == null) return null;

    final creator = programJSON["creatorProfile"];
    if (creator is! Map) return null;

    final profileRoot = creator["profileRoot"];
    final authorUsername = profileRoot is String ? profileRoot.split("/").elementAt(2) : "";

    final programCreated = DateTime.parse(programJSON["created"] as String).millisecondsSinceEpoch;
    final revision = programJSON["revision"];
    if (revision is! Map) return null;
    final programUpdated =
        DateTime.parse(revision["created"] as String).millisecondsSinceEpoch;

    final built = buildFilesFromCode(programType, (revision["code"] ?? "").toString());

    String? parent;
    final origin = programJSON["originScratchpad"];
    if (origin is Map && origin["deleted"] != true) {
        final originId = origin["url"]?.toString().split("/").last;
        if (originId != null && originId.isNotEmpty) {
            parent = "KA_$originId";
        }
    }

    final width = programType == "webpage" ? 600 : (programJSON["width"] ?? 400);
    final height = programJSON["height"] ?? 400;

    final doc = normalizeKaProgramDocument({
        "id": kaId,
        "title": programJSON["title"] ?? "",
        "type": programType,
        "likes": <dynamic>[],
        "forks": <dynamic>[],
        "likeCount": programJSON["sumVotesIncremented"] ?? 0,
        "forkCount": programJSON["spinoffCount"] ?? 0,
        "created": programCreated,
        "lastSaved": programUpdated,
        "flags": <dynamic>[],
        "width": width,
        "height": height,
        "fileNames": built.fileNames,
        "files": built.files,
        "folds": foldsToString(revision["folds"]),
        "author": {
            "id": creator["id"] ?? "",
            "username": authorUsername,
            "nickname": creator["nickname"] ?? "",
        },
        "parent": parent,
        "thumbnail": null,
        "discussions": <dynamic>[],
    });

    return doc;
}

Map<String, dynamic> kaProgramFromSqliteRow(Map<String, Object?> row) {
    final sqliteId = (row["id"] ?? "").toString();
    final code = row["code"]?.toString();
    final type = inferKaProgramType((row["type"] ?? "").toString(), code);
    final built = buildFilesFromCode(type, code);

    final thumbnail = thumbnailFromSqlite(row["thumbnail"]);

    String? parent;
    final origin = row["origin_scratchpad"]?.toString();
    if (origin != null && origin.isNotEmpty) {
        parent = "KA_$origin";
    }

    final foldsRaw = row["folds"]?.toString() ?? "";

    return normalizeKaProgramDocument({
        "id": "KA_$sqliteId",
        "title": row["title"]?.toString() ?? "",
        "type": type,
        "likes": <dynamic>[],
        "forks": <dynamic>[],
        "likeCount": row["votes"] ?? 0,
        "forkCount": row["spinoffs"] ?? 0,
        "created": row["created"] ?? 0,
        "lastSaved": row["updated"] ?? 0,
        "flags": <dynamic>[],
        "width": row["width"] ?? 400,
        "height": row["height"] ?? 400,
        "fileNames": built.fileNames,
        "files": built.files,
        "folds": foldsRaw,
        "author": {
            "id": row["author__id"]?.toString() ?? "",
            "username": row["author__name"]?.toString() ?? "",
            "nickname": row["author__nick"]?.toString() ?? "",
        },
        "parent": parent,
        "thumbnail": thumbnail,
        "discussions": <dynamic>[],
    });
}