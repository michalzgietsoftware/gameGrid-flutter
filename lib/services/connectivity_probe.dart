/// Whether the backend can be reached at all (S52). The connectivity controller polls it.
///
/// Implemented on the Supabase client (`supabase/supabase_connectivity_probe.dart`); tests pass a fake.
abstract class ConnectivityProbe {
  /// True when a request reached the server, whatever it answered. False when no response came back.
  Future<bool> isOnline();
}
