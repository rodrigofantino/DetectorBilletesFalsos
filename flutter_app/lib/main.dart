import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_model.dart';
import 'core/catalog.dart';
import 'services/platform_services.dart';
import 'services/click_sound.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final prefs = await SharedPreferences.getInstance();
  final catalog = Catalog();
  await catalog.load();
  final legacy = await PlatformServices.readLegacyState();
  await AppModel.importLegacyState(prefs, legacy);
  final model = AppModel(catalog, prefs);
  final services = PlatformServices(prefs);
  runApp(BanknoteApp(model: model, services: services));
  unawaited(ClickSound.initialize());
  unawaited(services.initialize());
}
