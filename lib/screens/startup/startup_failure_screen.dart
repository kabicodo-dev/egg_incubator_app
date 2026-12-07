import 'package:flutter/material.dart';
import 'package:egg_incubator_app/models/farmer_notice.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';

class StartupFailureScreen extends StatelessWidget {
  const StartupFailureScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: FarmerNoticeCard(
            notice: FarmerNotice(
              title: 'SmartHatch could not start',
              message:
                  'Close and reopen the app. If this continues, ask the '
                  'team to check this build’s account configuration.',
              tone: FarmerNoticeTone.error,
            ),
          ),
        ),
      ),
    ),
  );
}
