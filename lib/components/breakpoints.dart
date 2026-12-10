import 'package:flutter/widgets.dart';

import '../design/tokens.dart';

/// True when the surface is at least [AppLayout.wideBreakpoint] dp wide.
bool isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= AppLayout.wideBreakpoint;
