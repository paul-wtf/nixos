{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  quickshell,
  qt6,
  imagemagick,
  libnotify,
  tesseract,
  util-linux,
  wl-clipboard,
  xdg-utils,
  zbar,
  palette,
}:

stdenvNoCC.mkDerivation {
  pname = "rishot";
  version = "0-unstable-2026-11-19";

  src = fetchFromGitHub {
    owner = "Gakuseei";
    repo = "rishot";
    rev = "f210e1722c2b8b0cbecc25d6b0322c7aa1002625";
    hash = "sha256-4wuJ4jEr23Q16WkHcooNeRJ5r8qg/9qSldkbcvazJtQ=";
  };

  # Takes the interface's accent from RISHOT_ACCENT.
  patches = [ ./rishot-accent.patch ];

  nativeBuildInputs = [ makeWrapper ];

  # Ctrl+U and its button post the shot to a public file host without asking.
  # The cliphist service already records the clipboard, so rishot's own call
  # would add large shots a second time as JPEG.
  postPatch = ''
    substituteInPlace src/shell.qml \
      --replace-fail 'else if (e.key === Qt.Key_U) { if (root.phase === "editing") root.doUpload(); e.accepted = true; }' "" \
      --replace-fail '"https://litterbox.catbox.moe/resources/internals/api.php"' '""' \
      --replace-fail 'if command -v cliphist >/dev/null 2>&1; then ' 'if false; then '
    substituteInPlace src/Toolbar.qml \
      --replace-fail 'icon: "upload"' 'icon: "upload"; visible: false'
    substituteInPlace src/Singletons/Theme.qml \
      --replace-fail '@onAccent@' '${palette.hex.onAccent}'
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/rishot
    cp -r src $out/share/rishot/src
    install -Dm755 bin/rishot $out/bin/rishot
    install -Dm644 LICENSE $out/share/licenses/rishot/LICENSE
    wrapProgram $out/bin/rishot \
      --set RISHOT_CONFIG_DIR $out/share/rishot/src \
      --prefix NIXPKGS_QT6_QML_IMPORT_PATH : ${qt6.qt5compat}/${qt6.qtbase.qtQmlPrefix} \
      --prefix PATH : ${
        lib.makeBinPath [
          quickshell
          imagemagick
          libnotify
          tesseract
          util-linux
          wl-clipboard
          xdg-utils
          zbar
        ]
      }
    runHook postInstall
  '';

  meta = {
    description = "Wayland screenshot and annotation overlay built on Quickshell";
    homepage = "https://github.com/Gakuseei/rishot";
    license = lib.licenses.mit;
    mainProgram = "rishot";
    platforms = lib.platforms.linux;
  };
}
