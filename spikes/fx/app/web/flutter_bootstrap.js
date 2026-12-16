{{flutter_js}}
{{flutter_build_config}}

const params = new URLSearchParams(window.location.search);
const config = { canvasKitBaseUrl: "canvaskit/" };
if (params.get("wasmWebkit") === "1") config.wasmAllowList = { webkit: true };
if (params.get("renderer")) config.renderer = params.get("renderer");
if (params.get("st") === "1") config.forceSingleThreadedSkwasm = true;
_flutter.loader.load({ config });
