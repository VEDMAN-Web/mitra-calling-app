import 'package:flutter/material.dart';

import '../../../core/constants/app_dimensions.dart';

/// Same grid for Exclusive and VIP so cards keep one size everywhere.
const discoverGridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 2,
  mainAxisSpacing: AppDimensions.md,
  crossAxisSpacing: AppDimensions.md,
  childAspectRatio: 0.75,
);
