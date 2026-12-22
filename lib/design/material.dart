// Compatibility boundary for Material imports.
// The pinned CPF Flutter 3.44.9 toolchain cannot resolve material_ui yet, which
// requires Flutter 3.47 or newer. Keep the deprecated Flutter import in this
// one file so the analyzer still catches other deprecated API usage elsewhere.
// ignore: deprecated_member_use
export 'package:flutter/material.dart';
