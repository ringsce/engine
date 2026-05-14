// build.js — esbuild bundler script (CTM Web DSL)
import esbuild from "esbuild";

const isProd = process.env.NODE_ENV === "production";

await esbuild.build({
  entryPoints: ["src/app.js"],
  outfile:     "dist/bundle.js",
  bundle:      true,
  minify:      isProd,
  sourcemap:   !isProd,
  format:      "esm",
  target:      ["es2020"],
  logLevel:    "info",
}).catch(() => process.exit(1));
