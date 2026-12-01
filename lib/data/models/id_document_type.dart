import 'package:flutter/material.dart';

enum IdDocumentType {
  aadhaar('Aadhaar card', Icons.badge_outlined, 'aadhaar'),
  drivingLicence(
    'Driving licence',
    Icons.credit_card_rounded,
    'driving_licence',
  ),
  passport('Passport', Icons.menu_book_rounded, 'passport'),
  voterId('Voter ID', Icons.how_to_vote_outlined, 'voter_id');

  const IdDocumentType(this.label, this.icon, this.apiValue);

  final String label;
  final IconData icon;

  /// `idType` value for `POST /partners/verification`.
  final String apiValue;
}
