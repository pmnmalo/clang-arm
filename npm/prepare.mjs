// package.json from package-in.json: its version the LLVM's and the package's build number, RELEASE_VERSION (a v* tag's:
// v22.1.0-1 -> 22.1.0-1) when given, else the LLVM's and -dev.<the commits of this repository>.
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
const llvm = fs.readFileSync('../arm-prefix/llvm-version', 'utf8').trim();
const commits = execFileSync('git', ['rev-list', '--count', 'HEAD'], { encoding: 'utf8' }).trim();
const version = (process.env.RELEASE_VERSION || '').replace(/^v/, '') || `${llvm}-dev.${commits}`;
if (!version.startsWith(`${llvm}-`)) throw new Error(`the version ${version} is not the LLVM's, ${llvm}, and a build number`);
const pkg = JSON.parse(fs.readFileSync('package-in.json', 'utf8'));
pkg.version = version;
pkg.scripts.build += ` --define:VERSION=\\"${version}\\"`;
fs.writeFileSync('package.json', `${JSON.stringify(pkg, null, 2)}\n`);
console.log(`version ${version}`);
