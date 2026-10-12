import * as SecureStore from "expo-secure-store";
import { authService } from "./authService";
const key = "crick-routes.accounts.v1";
export const auth = authService({
  get: () => SecureStore.getItemAsync(key),
  set: (value) =>
    SecureStore.setItemAsync(key, value, {
      keychainAccessible: SecureStore.WHEN_UNLOCKED_THIS_DEVICE_ONLY,
    }),
});
