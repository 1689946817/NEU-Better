import 'package:flutter/material.dart';

void showEcodeFromShortcut(BuildContext context, VoidCallback selectTab) {
  Navigator.of(context).popUntil((route) => route.isFirst);
  selectTab();
}
