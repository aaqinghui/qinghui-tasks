// Compatibility boundary for Material imports.
// The pinned CPF Flutter 3.44.9 toolchain cannot resolve material_ui yet, which
// requires Flutter 3.47 or newer. Keep the deprecated Flutter import in this
// one file so the analyzer still catches other deprecated API usage elsewhere.
// CPF alone exports this internal type. Hide it here, allowing only the
// missing-name diagnostic for the official SDK on this same directive.
// ignore: deprecated_member_use, undefined_hidden_name
export 'package:flutter/material.dart' hide TranslateAnimationSource;
