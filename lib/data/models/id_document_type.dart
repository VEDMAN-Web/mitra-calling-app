import 'package:flutter/material.dart';

enum IdDocumentType {
  aadhaar('Aadhaar card', Icons.badge_outlined),
  drivingLicence('Driving licence', Icons.credit_card_rounded),
  passport('Passport', Icons.menu_book_rounded),
  voterId('Voter ID', Icons.how_to_vote_outlined);

  const IdDocumentType(this.label, this.icon);

  final String label;
  final IconData icon;
}
