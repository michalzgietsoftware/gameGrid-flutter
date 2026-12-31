{{flutter_js}}
{{flutter_build_config}}

// S163: versioned asset path. CI replaces the placeholder below with the short commit sha
// (agent_docs/ci-cd.md); netlify.toml serves /b/<id>/* from the same files as /*.
// A local build or `flutter run` keeps the placeholder and uses the plain `assets/` path.
const buildId = "__BUILD_ID__";
const config = buildId.startsWith("__") ? {} : { assetBase: "b/" + buildId + "/" };
_flutter.loader.load({ config: config });
