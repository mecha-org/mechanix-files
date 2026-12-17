import 'package:highlight/highlight_core.dart' show Mode;
import 'package:highlight/languages/bash.dart';
import 'package:highlight/languages/cpp.dart';
import 'package:highlight/languages/dart.dart';
import 'package:highlight/languages/ini.dart';
import 'package:highlight/languages/java.dart';
import 'package:highlight/languages/javascript.dart';
import 'package:highlight/languages/json.dart';
import 'package:highlight/languages/markdown.dart';
import 'package:highlight/languages/python.dart';
import 'package:highlight/languages/ruby.dart';
import 'package:highlight/languages/rust.dart';
import 'package:highlight/languages/sql.dart';
import 'package:highlight/languages/xml.dart';
import 'package:highlight/languages/yaml.dart';
import 'package:path/path.dart' as p;

/// Highlighting language for [path], or null for plain text.
Mode? codeLanguageFor(String path) {
  return switch (p.extension(path).toLowerCase()) {
    '.dart' => dart,
    '.yaml' || '.yml' => yaml,
    '.sql' => sql,
    '.json' => json,
    '.java' => java,
    '.c' || '.h' || '.cpp' || '.cc' || '.hpp' => cpp,
    '.js' => javascript,
    '.py' => python,
    '.ini' || '.toml' => ini,
    '.rb' => ruby,
    '.xml' => xml,
    '.rs' => rust,
    '.sh' => bash,
    '.md' => markdown,
    _ => null,
  };
}
