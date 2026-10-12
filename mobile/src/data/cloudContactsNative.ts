import * as SecureStore from "expo-secure-store";
import { contactStore } from "./cloudContacts";
const key = "crick-routes.private-player-contacts.v1";
/** Contacts never enter cloud documents, scorecards, match exports or shared backups. */
export const contacts = contactStore({
  get: () => SecureStore.getItemAsync(key),
  set: (value) =>
    SecureStore.setItemAsync(key, value, {
      keychainAccessible: SecureStore.WHEN_UNLOCKED_THIS_DEVICE_ONLY,
    }),
});
