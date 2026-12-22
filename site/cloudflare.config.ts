import { defineConfig } from "cf/config";

export default defineConfig({
  worker: {
    name: "louder-site",
    compatibilityDate: "2026-12-17",
    assets: {
      htmlHandling: "auto-trailing-slash",
      notFoundHandling: "404-page",
    },
    domains: ["louder.now", "www.louder.now"],
  },
});
