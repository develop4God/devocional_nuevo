import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/services/i_analytics_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:flutter/material.dart';

import 'choice_sheet.dart';

class AddEntryChoiceModal extends StatelessWidget {
  final VoidCallback onAddPrayer;
  final VoidCallback onAddThanksgiving;
  final VoidCallback onAddTestimony;
  final String source; // 'devocionales_page' or 'prayers_page'

  const AddEntryChoiceModal({
    super.key,
    required this.onAddPrayer,
    required this.onAddThanksgiving,
    required this.onAddTestimony,
    this.source = 'unknown',
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceSheet(
      title: 'devotionals.choose_option'.tr(),
      items: [
        _item(context, '🙏', 'prayer.prayer'.tr(), 'prayer', onAddPrayer),
        _item(context, '☺️', 'thanksgiving.thanksgiving'.tr(), 'thanksgiving',
            onAddThanksgiving),
        _item(context, '✨', 'testimony.testimony'.tr(), 'testimony',
            onAddTestimony),
      ],
    );
  }

  Widget _item(
    BuildContext context,
    String emoji,
    String label,
    String choice,
    VoidCallback onTap,
  ) {
    return ChoiceSheetItem(
      icon: Text(emoji, style: const TextStyle(fontSize: 40)),
      label: label,
      onTap: () {
        // Log analytics event
        getService<IAnalyticsService>().logFabChoiceSelected(
          source: source,
          choice: choice,
        );
        Navigator.pop(context);
        onTap();
      },
    );
  }
}
