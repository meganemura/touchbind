// The site of TouchBind: README.md at /touchbind/ and README.ja.md at /touchbind/ja/.
// It has no text of its own; scripts/sync.ts writes both pages before each build.
import starlight from "@astrojs/starlight";
import { defineConfig } from "astro/config";

export default defineConfig({
  site: "https://meganemura.github.io",
  base: "/touchbind",
  integrations: [
    starlight({
      title: "TouchBind",
      defaultLocale: "root",
      locales: {
        root: { label: "English", lang: "en" },
        ja: { label: "日本語", lang: "ja" },
      },
      social: [{ icon: "github", label: "GitHub", href: "https://github.com/meganemura/touchbind" }],
      favicon: "/favicon.png",
      logo: { src: "./public/favicon.png" },
      // A sidebar that links the one page repeats the title. The splash template drops the
      // sidebar too, but then a phone has no menu, so no language picker and no table of contents.
      sidebar: [],
      // Each page sets its own editUrl to the README it came from.
      editLink: { baseUrl: "https://github.com/meganemura/touchbind/edit/main/" },
      lastUpdated: false,
      // Search over one page finds nothing that the browser cannot find on the page.
      pagefind: false,
    }),
  ],
});
