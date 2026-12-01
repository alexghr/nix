{
  lib,
  buildGoModule,
  fetchFromGitHub,
  versionCheckHook,
}:
buildGoModule (finalAttrs: {
  pname = "forgejo-mcp";
  version = "3.6.0";

  src = fetchFromGitHub {
    owner = "goern";
    repo = "forgejo-mcp";
    tag = "v${finalAttrs.version}";
    hash = "sha256-E2OlsNr9SLLPPg2ZRQW5j6YXm82EW8mlELQSqym7jAA=";
  };

  vendorHash = "sha256-343U6Gl6GMee7uWDXP/4b0xlKi22b31VUNAhLgwG/Z4=";

  ldflags = ["-s" "-X main.Version=${finalAttrs.version}"];

  __darwinAllowLocalNetworking = true;
  nativeInstallCheckInputs = [versionCheckHook];
  doInstallCheck = true;

  meta = {
    description = "Model Context Protocol server for the Forgejo REST API";
    homepage = "https://git.b4mad.industries/agentic-forges/forgejo-mcp";
    license = lib.licenses.gpl3Plus;
    mainProgram = "forgejo-mcp";
  };
})
