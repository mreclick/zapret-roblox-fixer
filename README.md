# Roblox Zapret Fix (Roblox Image Fixer)

Small Windows `.bat` script that auto-fixes common Roblox image loading issues when using **zapret**.

## What it does

- Finds a running `zapret` (`winws` / `winws2`) process or zapret service
- Detects the zapret folder and checks `lists/list-general-user.txt`
- Adds missing Roblox-related domains if needed (`rbxcdn.com`, `roblox.com`, `roblox-api.arkoselabs.com`)
- Restarts the `zapret` service if domains were added
- Detects the active network adapter
- Sets a working DNS (Quad9 first), flushes DNS cache
- Checks access to Roblox CDN/domains (`tr.rbxcdn.com`, `t0.rbxcdn.com`, `thumbnails.roblox.com`)
- Tries fallback DNS providers automatically (Cloudflare, Google, AdGuard) if needed
- Prints a clear success/fail result

## Usage

1. Download/clone this repo
2. Run **`Fix-Roblox-Images.bat`** as Administrator (it will ask for elevation automatically)
3. Wait for the check
4. If you see `SUCCESS - You can launch Roblox now`, launch Roblox

## Files

- `Fix-Roblox-Images.bat` - main script
- `roblox-fix.log` - created after run (local log)

## Notes

- The script changes DNS on the currently active network adapter.
- If needed, it can also add Roblox domains to your zapret user list and restart the zapret service.
- Works best with zapret setups that use the standard `lists/` folder structure.

## Disclaimer

Use at your own risk. Check your local laws and network policies before using DPI bypass tools.
