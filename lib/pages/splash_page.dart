import 'package:flutter/material.dart';

import '../components/loading_view.dart';

/// Shown by the auth guard while the session status is unknown (S11). Only a spinner, no copy.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: LoadingView());
}
