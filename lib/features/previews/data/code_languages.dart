import 'package:path/path.dart' as p;
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/c.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/ini.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/ruby.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart' show Mode;

/// Highlighting language for [path], or null for plain text.
Mode? codeLanguageFor(String path) {
  return switch (p.extension(path).toLowerCase()) {
    '.dart' => langDart,
    '.yaml' || '.yml' => langYaml,
    '.sql' => langSql,
    '.json' => langJson,
    '.java' => langJava,
    '.c' || '.h' => langC,
    '.cpp' || '.cc' || '.hpp' => langCpp,
    '.js' => langJavascript,
    '.py' => langPython,
    '.ini' || '.toml' => langIni,
    '.rb' => langRuby,
    '.xml' => langXml,
    '.rs' => langRust,
    '.sh' => langBash,
    '.md' => langMarkdown,
    _ => null,
  };
}
