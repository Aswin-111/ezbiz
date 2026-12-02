# Printer testing checklist

This checklist is for someone with a real thermal receipt printer and a phone with the ezbiz app (billing mode enabled for the company).

You need:
- A 58 mm or 80 mm ESC/POS receipt printer (Bluetooth or Wi-Fi/LAN), charged, with paper loaded.
- The app logged in as a rep of a company with module `B`.
- The phone's Bluetooth turned on (for a Bluetooth printer).

## 1. Pair the printer (Bluetooth)

1. Turn the printer on.
2. On the phone, open **Android Settings → Bluetooth → Pair new device** and pair the printer. The PIN is often `0000` or `1234` (see its manual).

   The app only lists printers that are already paired.

## 2. Pick it in the app

1. In the app, open the menu → **Settings**.
2. Under **Printer**, keep **Bluetooth** selected and tap **Choose Bluetooth printer**.
3. Allow the Bluetooth permission when asked. If you refuse, the app explains why it needs it and offers **Open settings**.
4. Tap your printer in the list. Its name and address now show under **Printer**.

For a **Wi-Fi/LAN** printer, select **Wi-Fi / LAN**, enter its IP address (print the printer's self-test page to find it) and port `9100`, then tap **Save network printer**.

## 3. Paper width and characters per line

1. Under **Paper**, choose **58 mm** or **80 mm**. Characters per line and printable dots reset to 32 / 384 (58 mm) or 48 / 576 (80 mm).
2. Tap **Width ruler** under **Test prints**. It prints a numbered line and a box exactly as wide as the "characters per line" setting.
   - **Box fits on one line, right edge visible:** the setting is right.
   - **Right edge wraps onto the next line or is cut off:** lower **Characters per line** (e.g. 32 → 30 → 28) and print the ruler again.
   - **Box ends well before the paper edge:** your printer uses a smaller font. Raise the value (e.g. 32 → 42 on some 58 mm printers, 48 → 64 on some 80 mm printers).
3. If images print narrower or wider than the paper, adjust **Printable dots** the same way. 384 and 576 suit most printers; some 80 mm printers use 512.

## 4. Text styles

Tap **Text styles**. You should see normal, **bold** and double-size text, then left, centre and right alignment, then "Rupee: Rs. 1,234.50".

## 5. Logo

1. Under **Bill logo**, choose a logo from the gallery. The preview shows it in black and white.
2. Tap **Logo** under **Test prints**.
   - **Logo prints correctly:** keep the current **Logo command**.
   - **Garbage characters, many blank lines, or nothing:** switch **Logo command** from **Raster (GS v 0)** to **Bit image (ESC \*)** (or the other way round) and print it again.
   - **Neither command works:** choose **Off**. Bills print without the logo, and the PDF still has it.

## 6. Text or image mode

- **Text (fast):** uses the printer's own font. ₹ prints as "Rs.". A line in another script (e.g. Malayalam) prints as a small picture of that line.
- **Image:** prints the whole bill as a picture. It looks the same as the PDF on every printer and handles ₹ and every language, but is slower.

Tap **Image mode** to see a sample with ₹, Malayalam and Hindi. Choose the mode that looks right on your printer.

## 7. Paper cut

1. Choose **None**, **Partial** or **Full** under **Paper cut** and set **Blank lines before cut** (default 4).
2. Tap **Cut**.
   - **Paper doesn't cut:** your printer may have no cutter. Choose **None** and tear the paper by hand.
   - **Cut goes through the last line:** raise the blank lines.

## 8. Sample bills

Tap **Sample bill R**, **Sample bill C** and **Sample bill N**. Check each one:
- **R:** title "TAX INVOICE", GSTIN, place of supply, HSN codes, CGST/SGST lines, and the tax summary table at the bottom.
- **C:** title "BILL OF SUPPLY" with "Composition taxable person, not eligible to collect tax on supplies" right under it, and no tax lines.
- **N:** title "BILL", no GSTIN, no tax.
- **All three:**
  - item names wrap and numbers line up on the right;
  - totals, amount in words, payment, old/new balance, bank/UPI, terms and "Authorised Signatory" appear.

## 9. Print a real bill (2 copies)

1. On Home tap **New Bill**, pick a customer, add items and tap **Save Bill → Save**.
2. Choose a payment and save.
3. On the result screen tap **Print**, set **Copies** to 2 and tap **Print**.
4. Check that both copies are identical and that neither says "Duplicate".
5. Open **Bills** from the menu, open the same bill and print it again. Reprinting works any number of times.

## Troubleshooting

| Problem | What to do |
|---|---|
| Garbled or missing text part-way down | Use a smaller **Chunk size** (e.g. 256 → 128 → 64) and/or a longer **Pause** (e.g. 20 → 50 → 100 ms) |
| Logo prints garbage or long blank strips | Switch **Logo command** (Raster ↔ Bit image), or set it to **Off** |
| Lines wrap or the right edge is cut off | Lower **Characters per line** and re-run the width ruler |
| Nothing prints at all | The printer may be in label (TSPL) mode or may not support ESC/POS. Switch it to receipt mode (see its manual), or use **Share PDF** |
| "Couldn't connect to the printer" | Check the printer is on, nearby, charged and not connected to another phone; tap **Retry**. The bill is already saved |
| Bluetooth printer not in the list | Pair it first in Android Bluetooth settings |
| Network printer unreachable | Phone and printer must be on the same Wi-Fi; check the IP address and port 9100 |

## Not covered yet

Bluetooth Low Energy (BLE) printers are not supported. Use a Bluetooth Classic, Wi-Fi or LAN printer, or Share PDF.
