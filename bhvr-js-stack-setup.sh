#!/bin/bash

# --- ERROR HANDLING ---
set -e
set -u

# --- CONFIG TEMPLATES ---
JS_CONFIG_TEMPLATE=$(
	cat <<EOF
{
  "compilerOptions": {
    // Environment setup & latest features
    "lib": ["ESNext"],
    "target": "ESNext",
    "module": "Preserve",
    "moduleDetection": "force",
    "jsx": "react-jsx",
    "allowJs": true,

    // Bundler mode
    "moduleResolution": "bundler",
    "allowImportingTsExtensions": true,
    "verbatimModuleSyntax": true,
    "noEmit": true,

    // Best practices
    "strict": true,
    "skipLibCheck": true,
    "noFallthroughCasesInSwitch": true,
    "noUncheckedIndexedAccess": true,
    "noImplicitOverride": true,

    // Some stricter flags (disabled by default)
    "noUnusedLocals": false,
    "noUnusedParameters": false,
    "noPropertyAccessFromIndexSignature": false
  }
}
EOF
)

SHARED_PACKAGE_JSON=$(
	cat <<EOF
{
  "name": "@app/shared",
  "version": "0.0.1",
  "type": "module",
  "main": "index.js"
}
EOF
)

SHARED_INDEX_JS=$(
	cat <<EOF
export const VERSION = "1.0.0";
export const API_URL = "http://localhost:3000";
EOF
)

SERVER_PACKAGE_JSON=$(
	cat <<EOF
{
  "name": "@app/server",
  "version": "0.0.1",
  "type": "module",
  "scripts": {
    "dev": "bun --watch index.js"
  },
  "dependencies": {
    "hono": "latest",
    "@app/shared": "workspace:*"
  }
}
EOF
)

SERVER_INDEX_JS=$(
	cat <<EOF
import { Hono } from 'hono';
import { cors } from "hono/cors";
import { VERSION } from "@app/shared";

const app = new Hono();
app.use('/*', cors());

app.get('/health', (c) => c.json({ status: 'ok', version: VERSION }));

console.log("Server running on http://localhost:3000");
export default { port: 3000, fetch: app.fetch };
EOF
)

CLIENT_APP_JSX=$(
	cat <<'EOF'
import { useEffect, useState } from "react";
import { API_URL } from "@app/shared";

function App() {
  const [data, setData] = useState(null);

  useEffect(() => {
    fetch(`${API_URL}/health`)
      .then((res) => res.json())
      .then((json) => setData(json.status));
  }, []);

  return (
    <div>
      <h1>server status: {data ? data : "loading..."}</h1>
    </div>
  );
}

export default App;
EOF
)

README_MD=$(
	cat <<'EOF'
# bhvr (JavaScript) 🦫

A full-stack JavaScript monorepo using Bun, Hono, Vite, and React. Inspired by the original bhvr stack: [bhvr.dev](https://bhvr.dev).

### Installation

```bash
# Install dependencies for all workspaces
bun install
```
## Quickstart

Make sure [bun](https://bun.sh) is installed.

### Development

```bash
# Run all workspaces
bun run dev

# Or run individual workspaces directly
bun run dev:client    # Run the Vite dev server for React
bun run dev:server    # Run the Hono backend
EOF
)

cleanup() {
	local exit_code=$?
	if [ $exit_code -ne 0 ]; then
		echo -e "\n Error occurred! Cleaning up directory: $ROOT_DIR"
		cd ..
		rm -rf "$ROOT_DIR"
	fi
}

trap cleanup EXIT

# --- SETUP ---
# --- INITIAL CHECKS ---
if ! command -v bun &>/dev/null; then
	echo "Error: 'bun' is not installed."
	exit 1
fi

read -p "Enter project name: " PROJECT_NAME
if [ -z "$PROJECT_NAME" ]; then
	echo "Error: Project name is required!"
	exit 1
fi

ROOT_DIR=$(pwd)/$PROJECT_NAME
if [ -d "$ROOT_DIR" ]; then
	echo "Error: Directory $PROJECT_NAME already exists!"
	exit 1
fi

# --- PROJECT SCAFFOLDING ---
echo "Initializing $PROJECT_NAME..."
mkdir -p $ROOT_DIR/client $ROOT_DIR/server $ROOT_DIR/shared
cd $ROOT_DIR

cat <<EOF >package.json
{
  "name": "$PROJECT_NAME",
  "version": "0.0.1",
  "type": "module",
  "workspaces": [
    "./client",
    "./server",
    "./shared"
  ],
  "scripts": {
    "dev:server": "bun run --cwd server dev",
    "dev:client": "bun run --cwd client dev",
    "dev": "bun --filter \"*\" dev"
  }
}
EOF

# --- SHARED ---
echo "Setting up shared package..."
cd shared
echo "$SHARED_PACKAGE_JSON" >package.json
echo "$SHARED_INDEX_JS" >index.js
echo "$JS_CONFIG_TEMPLATE" >jsconfig.json

# --- SERVER ---
echo "Setting up server (Hono)..."
cd "$ROOT_DIR/server"
echo "$SERVER_PACKAGE_JSON" >package.json
echo "$SERVER_INDEX_JS" >index.js
echo "$JS_CONFIG_TEMPLATE" >jsconfig.json

# --- CLIENT ---
cd "$ROOT_DIR"
echo "Setting up client..."
bunx create-vite client --template react --no-interactive

cd client
sed -i 's/"name": "client"/"name": "@app\/client"/' package.json
sed -i 's/"dependencies": {/"dependencies": { "@app\/shared": "workspace:*",/' package.json

rm -f src/App.css src/index.css
echo "/* global styles */" >src/index.css

echo "$CLIENT_APP_JSX" >src/App.jsx
echo "$JS_CONFIG_TEMPLATE" >jsconfig.json

# --- INSTALL DEPENDENCIES ---
cd "$ROOT_DIR"
echo "Connecting workspaces and installing dependencies..."
bun install --silent

# --- CLEAR UP ---
find . -maxdepth 2 -name ".gitignore" -not -path "./.gitignore" -delete
find . -maxdepth 2 -name "README.md" -delete
find . -maxdepth 2 -name "bun.lock*" -not -path "./bun.lock*" -delete

cd $ROOT_DIR
cat <<EOF >.gitignore
# Dependencies
node_modules/
EOF

echo "$README_MD" >readme.md

echo ""
echo "BHVR-JS Project created successfully!"
echo "------------------------------"
echo "  cd $PROJECT_NAME"
echo "  bun run dev"
echo "------------------------------"

trap - EXIT
