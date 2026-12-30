{ lib, stdenvNoCC, fetchFromGitHub, fetchPnpmDeps, nodejs, pnpm_11, pnpmConfigHook }:
let
  pin = lib.importJSON ./source.json;
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "visualize-skill";
  inherit (pin) version;

  src = fetchFromGitHub {
    owner = "Aaryan1524";
    repo = "Visualize";
    inherit (pin) rev hash;
  };

  # Upstream writes new projects and the voice model into its own folder, which is
  # read-only here. Projects import from ROOT, so it must outlive this store path.
  postPatch = ''
    substituteInPlace scripts/new-studio.mjs --replace-fail \
      'const ROOT = realpathSync(resolve(HERE, ".."));' \
      'const ROOT = join(process.env.HOME, ".claude/skills/visualize");'
    substituteInPlace scripts/new-lesson.mjs \
      --replace-fail \
        'const ROOT = resolve(import.meta.dirname, "..");' \
        'const ROOT = join(process.env.HOME, ".claude/skills/visualize");' \
      --replace-fail 'examples = realpathSync(SPECS);' 'examples = SPECS;'
    substituteInPlace scripts/studio-voice.mjs --replace-fail \
      'return await import("kokoro-js");' \
      'const kokoro = await import("kokoro-js");
    (await import("@huggingface/transformers")).env.cacheDir = join(process.env.XDG_CACHE_HOME || join(process.env.HOME, ".cache"), "visualize-skill");
    return kokoro;'
    substituteInPlace SKILL.md --replace-fail \
      'Without `--dir`, lessons go to `examples/studio/<slug>/`.' \
      'This copy of the skill is read-only and its dependencies are installed: always pass `--dir` with a folder outside `<skill>`, and never run `npm install` or `pnpm install`.'
  '';

  nativeBuildInputs = [ nodejs pnpm_11 pnpmConfigHook ];

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    pnpm = pnpm_11;
    fetcherVersion = 5;
    hash = pin.pnpmHash;
  };

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    rm -rf .github
    ln -s .pnpm/node_modules/@huggingface node_modules/@huggingface
    cp -r . $out
    runHook postInstall
  '';

  dontFixup = true;
})
