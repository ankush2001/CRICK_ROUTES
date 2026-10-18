import { InteractionManager } from "react-native";

/** Long enough for a page sheet or menu to finish sliding away on iOS. */
export const sheetCloseMs = 450;

/**
 * Waits until a closing sheet or menu has finished animating. iOS can present only one sheet
 * at a time, so a share sheet opened mid-dismissal never appears (panel #5, Aanya twice).
 */
export function afterSheetsClose(ms = sheetCloseMs): Promise<void> {
  return new Promise((resolve) => {
    InteractionManager.runAfterInteractions(() => setTimeout(resolve, ms));
  });
}
