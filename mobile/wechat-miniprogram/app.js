const { useTheme } = require("./stores/theme");
const { useAuth } = require("./stores/auth");

App({
  onLaunch() {
    useTheme.getState().hydrate();
    useAuth.getState().hydrate();
  },
});
