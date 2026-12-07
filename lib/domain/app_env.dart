/// Deployment environment, set by the `ENV_NAME` define.
///
/// Lives in the domain layer so that [FeatureFlags] can select defaults by environment without
/// domain importing services. `AppConfig` (services) parses the raw name into this enum.
enum AppEnv { local, integration, prod }
