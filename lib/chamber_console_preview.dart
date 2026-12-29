import 'package:flutter/material.dart';
import 'package:egg_incubator_app/app.dart';
import 'package:egg_incubator_app/screens/hardware/chamber_console_page.dart';

/// Isolated UI preview entry point for the Incubator + Brooder console.
/// Intentionally no Supabase, credentials, serial transport or hardware access.
/// The page itself opens in its explicitly labelled preview-data mode.
void main() => runApp(const ChamberConsolePreviewApp());

class ChamberConsolePreviewApp extends StatelessWidget {
  const ChamberConsolePreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const SmartHatchApp(home: ChamberConsolePage());
  }
}
