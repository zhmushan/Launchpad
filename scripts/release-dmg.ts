import { $ } from "bun";
import { cp, mkdir, rm, stat } from "node:fs/promises";
import path from "node:path";

const PROJECT = "Launchpad.xcodeproj";
const SCHEME = "Launchpad";
const CONFIGURATION = "Release";
const APP_NAME = "Launchpad";

const root = process.cwd();
const buildRoot = path.join(root, ".build");
const derivedDataPath = path.join(buildRoot, "DerivedData");
const stageDir = path.join(buildRoot, "dmg-stage");
const distDir = path.join(root, "dist");

const appPath = path.join(
  derivedDataPath,
  "Build",
  "Products",
  CONFIGURATION,
  `${APP_NAME}.app`
);

function nowStamp() {
  const d = new Date();
  const pad = (v: number) => String(v).padStart(2, "0");
  return `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}-${pad(
    d.getHours()
  )}${pad(d.getMinutes())}`;
}

async function resolveVersionTag() {
  try {
    const output =
      await $`xcodebuild -showBuildSettings -project ${PROJECT} -scheme ${SCHEME} -configuration ${CONFIGURATION}`.text();

    const marketing =
      output.match(/^\s*MARKETING_VERSION\s*=\s*(.+)\s*$/m)?.[1]?.trim() ?? "";
    const build =
      output.match(/^\s*CURRENT_PROJECT_VERSION\s*=\s*(.+)\s*$/m)?.[1]?.trim() ??
      "";

    if (marketing && build) return `v${marketing}(${build})`;
    if (marketing) return `v${marketing}`;
    if (build) return `build-${build}`;
  } catch {
    // Fall back to timestamp if build settings cannot be resolved.
  }

  return nowStamp();
}

async function ensureExists(target: string) {
  try {
    await stat(target);
  } catch {
    throw new Error(`File not found: ${target}`);
  }
}

async function main() {
  const versionTag = await resolveVersionTag();
  const dmgName = `${APP_NAME}-${versionTag}.dmg`;
  const dmgPath = path.join(distDir, dmgName);
  const tempDmgPath = path.join(buildRoot, `${APP_NAME}-temp.dmg`);
  const stageAppPath = path.join(stageDir, `${APP_NAME}.app`);

  console.log("1) Building macOS Release app...");
  await $`xcodebuild -project ${PROJECT} -scheme ${SCHEME} -configuration ${CONFIGURATION} -destination platform=macOS -derivedDataPath ${derivedDataPath} build`.quiet();

  await ensureExists(appPath);

  console.log("2) Preparing staging folder...");
  await rm(stageDir, { recursive: true, force: true });
  await mkdir(stageDir, { recursive: true });
  await mkdir(distDir, { recursive: true });
  await cp(appPath, stageAppPath, { recursive: true });

  console.log("3) Creating DMG...");
  await rm(dmgPath, { force: true });
  await rm(tempDmgPath, { force: true });
  await $`hdiutil detach /Volumes/${APP_NAME}`.quiet().nothrow();

  await $`hdiutil create -size 300m -fs HFS+ -volname ${APP_NAME} -ov ${tempDmgPath}`;

  const attachOutput =
    await $`hdiutil attach -readwrite -noverify -noautoopen ${tempDmgPath}`.text();
  const mountPoint =
    attachOutput
      .split("\n")
      .map((line) => line.trim())
      .filter(Boolean)
      .map((line) => line.split(/\s+/).pop())
      .find((col) => col?.startsWith("/Volumes/")) ?? "";

  if (!mountPoint) {
    throw new Error("Failed to mount temporary DMG.");
  }

  await cp(stageAppPath, path.join(mountPoint, `${APP_NAME}.app`), {
    recursive: true,
  });
  await rm(path.join(mountPoint, "Applications"), { force: true });
  await $`ln -s /Applications ${path.join(mountPoint, "Applications")}`;
  await $`hdiutil detach ${mountPoint}`;

  await $`hdiutil convert ${tempDmgPath} -ov -format UDZO -o ${dmgPath}`;
  await rm(tempDmgPath, { force: true });

  console.log(`Done: ${dmgPath}`);
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : String(error));
  process.exit(1);
});
