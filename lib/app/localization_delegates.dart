// Localization delegate compatibility for the official and CPF Flutter SDKs.
// Flutter 3.50 deprecated the flutter_localizations material/cupertino
// delegates in favor of separate packages that CPF 3.44.9 cannot resolve.
import 'package:flutter_localizations/flutter_localizations.dart';

// ignore: deprecated_member_use
const qhMaterialLocalizationsDelegate = GlobalMaterialLocalizations.delegate;
// ignore: deprecated_member_use
const qhCupertinoLocalizationsDelegate = GlobalCupertinoLocalizations.delegate;
