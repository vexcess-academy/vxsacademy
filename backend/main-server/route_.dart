import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as HTTP;

import '../lib/FileCache.dart';
import 'UserData.dart';
import '../lib/cryptography.dart';
import '../lib/file-io.dart';
import 'ProgramData.dart';
import 'hotlist.dart' show getKAProgram;
import '../lib/utils.dart';

import 'route_computer-programming.dart';
import 'route_API.dart';
import 'route_CDN.dart';

import '../../secrets/secrets.dart';

var fileCache = new FileCache(
    "./frontend/main/",
    {
        "main": "./frontend/main/page-template.html",
        "main-minimal": "./frontend/main/page-template-minimal.html",
        "human": "./frontend/main/human.json",
        // "computer-programming": "./frontend/main/pages/computer-programming/computer-programming.html",
        // "program": "./frontend/main/pages/computer-programming/program.html",
        // "program-fullscreen": "./frontend/main/pages/computer-programming/program-fullscreen.html",
        // "course": "./frontend/main/pages/computer-programming/course.html",
        // "browse": "./frontend/main/pages/computer-programming/browse.html",
        // "home": "./frontend/main/pages/home/home.html",
        // "login": "./frontend/main/pages/login/login.html",
        // "profile": "./frontend/main/pages/profile/profile.html",
        // "dev-logs": "./frontend/main/pages/logs/dev.html",
        // "finance-logs": "./frontend/main/pages/logs/finance.html",
        // "tos": "./frontend/main/pages/tos/tos.html",
        // "privacy-policy": "./frontend/main/pages/privacy-policy/privacy-policy.html",
    }, 1024
);

const DEFAULT_OG_TAGS = """
    <meta content="VExcess Academy" property="og:title" />
    <meta content="A website where anyone can learn to code and share their projects." property="og:description" />
    <meta content="/CDN/images/logo.png#a" property="og:image" />
""";

Future<String> createHTMLPage(String pg, UserData? userData, String openGraphTags) async {
    final stringifiedUserData = userData != null ? json.encode(userData.toMap()) : "null";
    final userDataBytes = bytesOf(stringifiedUserData);
    final base64UserData = base64.encode(userDataBytes);

    // String pageHTML = (await fileCache.get("main"))!;
    // return pageHTML
    //     .replaceFirst("<!-- OPEN GRAPH INSERT -->", openGraphTags)
    //     .replaceFirst("<!-- USER DATA INSERT -->", "<script>\n\tlet userData = JSON.parse(new TextDecoder(\"utf-8\").decode(Base64.decode(\"${base64UserData}\")));\n</script>")
    //     .replaceFirst("%svquery.body%", await fileCache.get(pg) ?? "");

    String pageHTML = (await fileCache.get("main"))!;
    final queryIdx = pg.indexOf("?");
    if (queryIdx != -1) {
        pg = pg.substring(0, queryIdx);
    }
    return pageHTML
        .replaceFirst("<!-- OPEN GRAPH INSERT -->", openGraphTags)
        .replaceFirst("<!-- USER DATA INSERT -->", "<script>\n\tlet userData = JSON.parse(new TextDecoder(\"utf-8\").decode(Base64.decode(\"${base64UserData}\")));\n</script>")
        .replaceFirst("%svquery.body%", """
            <script src="/CDN/build/${pg.split("/").last}.js" type="module"></script>
            <link href="/CDN/build/${pg.split("/").last}.css" rel="stylesheet">
        """);
}

Future<String> createMinimalHTMLPage(String pg, String openGraphTags) async {
    String pageHTML = (await fileCache.get("main-minimal"))!;
    final queryIdx = pg.indexOf("?");
    if (queryIdx != -1) {
        pg = pg.substring(0, queryIdx);
    }
    return pageHTML
        .replaceFirst("<!-- OPEN GRAPH INSERT -->", openGraphTags)
        .replaceFirst("%svquery.body%", """
            <script src="/CDN/build/${pg.split("/").last}.js" type="module"></script>
            <link href="/CDN/build/${pg.split("/").last}.css" rel="stylesheet">
        """);
}

// Future<String> compileSveltePage(String pg, UserData? userData, String openGraphTags) async {
//     final stringifiedUserData = userData != null ? json.encode(userData) : "null";
//     final userDataBytes = bytesOf(stringifiedUserData);
//     final base64UserData = base64.encode(userDataBytes);

//     String pageHTML = (await fileCache.get("main"))!;
//     return pageHTML
//         .replaceFirst("<!-- OPEN GRAPH INSERT -->", openGraphTags)
//         .replaceFirst("<!-- USER DATA INSERT -->", "<script>\n\tlet userData = JSON.parse(new TextDecoder(\"utf-8\").decode(Base64.decode(\"${base64UserData}\")));\n</script>")
//         .replaceFirst("%svquery.body%", await fileCache.get(pg) ?? "");
// }

typedef AP = String;
typedef AO = HttpResponse;
typedef AD = Map<String, dynamic>;

final Map<String, dynamic> routeTree = {
    "/clearCache": (AP path, AO out, AD data) async {
        if (!secrets.USE_PROXY) {
            Process.start(
                "bun", "run buildscript.js".split(" "),
                workingDirectory: "./frontend",
                mode: ProcessStartMode.inheritStdio
            );

            fileCache.clear();
            try {
                await HTTP.get(Uri.parse("http://127.0.0.1:${secrets.SANDBOX_PORT}/clearCache"));
            } catch (e) {
                // sandbox server must be offline
            }
            out.write("Cache Cleared");
        } else {
            out.write("clearCache disabled in production");
        }
        out.close();
    },
    "/": (AP path, AO out, AD data) async {
        // main path
        out.headers.add('Content-Type', 'text/html');
        out.add(utf8.encode(await createHTMLPage("home", data["userData"], DEFAULT_OG_TAGS)));
        out.close();
    },
    "/ping": (AP path, AO out, AD data) async {
        // main path
        out.headers.add('Content-Type', 'text/plain');
        out.write("Pong!");
        out.close();
    },
    "/human.json": (AP path, AO out, AD data) async {
        // human.json path
        out.headers.add('Content-Type', 'application/json');
        out.headers.add('Access-Control-Allow-Origin', '*');
        String humanjson = (await fileCache.get("human"))!;
        out.add(utf8.encode(humanjson));
        out.close();
    },
    "/login": (AP path, AO out, AD data) async {
        // login page
        out.headers.add('Content-Type', 'text/html');
        out.add(utf8.encode(await createHTMLPage("login", data["userData"], DEFAULT_OG_TAGS)));
    },
    "/change_password": (AP path, AO out, AD data) async {
        // login page
        out.headers.add('Content-Type', 'text/html');
        out.add(utf8.encode(await createHTMLPage("change_password", data["userData"], DEFAULT_OG_TAGS)));
    },
    "/profile/": (AP path, AO out, AD data) async {
        // profile page
        out.headers.add('Content-Type', 'text/html');
        out.add(utf8.encode(await createHTMLPage("profile", data["userData"], DEFAULT_OG_TAGS)));
    },
    "/logs/": (AP path, AO out, AD data) async {
        // logs path
        out.headers.add('Content-Type', 'text/html');
        out.add(utf8.encode(await createHTMLPage("logs_" + path, data["userData"], DEFAULT_OG_TAGS)));
    },
    "/tos": (AP path, AO out, AD data) async {
        // tos path
        out.headers.add('Content-Type', 'text/html');
        out.add(utf8.encode(await createHTMLPage("tos" + path, data["userData"], DEFAULT_OG_TAGS)));
    },
    "/settings": (AP path, AO out, AD data) async {
        // settings path
        out.headers.add('Content-Type', 'text/html');
        out.add(utf8.encode(await createHTMLPage("settings" + path, data["userData"], DEFAULT_OG_TAGS)));
    },
    "/privacy-policy": (AP path, AO out, AD data) async {
        // tos path
        out.headers.add('Content-Type', 'text/html');
        out.add(utf8.encode(await createHTMLPage("privacy-policy" + path, data["userData"], DEFAULT_OG_TAGS)));
    },
    "/search?": (AP path, AO out, AD data) async {
        // tos path
        out.headers.add('Content-Type', 'text/html');
        out.add(utf8.encode(await createHTMLPage("search?" + path, data["userData"], DEFAULT_OG_TAGS)));
    },
    "/computer-programming": (AP path, AO out, AD data) async {
        // computer programming home
        out.headers.add('Content-Type', 'text/html');
        out.add(utf8.encode(await createHTMLPage("computer-programming", data["userData"], DEFAULT_OG_TAGS)));
    },
    "/computer-programming/": routeTree_computerprogramming,
    "/API/": routeTree_API,
    "/CDN/": routeFn_CDN
};