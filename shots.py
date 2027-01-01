# Pictures of the app on the iPhone over USB: Developer Mode on, unlocked, once per restart "python -m pymobiledevice3 mounter auto-mount".
#   python shots.py FOLDER "NAME:-show home" "NAME:-show all -tab 2 -look light" "NAME:-show limits -big YES"      pages: Preview.swift
# It takes what is on the screen, notifications too.
import asyncio, os, sys, time
from pymobiledevice3.remote.userspace_tunnel import UserspaceRsdTunnel
from pymobiledevice3.services.dvt.instruments.dvt_provider import DvtProvider
from pymobiledevice3.services.dvt.instruments.process_control import ProcessControl
from pymobiledevice3.services.dvt.instruments.screenshot import Screenshot
A = os.environ["NUBI_BUNDLE_ID"]  # as installed by xtool: XTL-<your team>.app.nubi.phone
async def main():
    tunnel = UserspaceRsdTunnel()
    rsd = await tunnel.aopen()
    try:
        async with DvtProvider(rsd) as dvt, ProcessControl(dvt) as run, Screenshot(dvt) as cam:
            for job in sys.argv[2:]:
                name, args = job.split(":"); t = time.time()
                pid = await run.launch(bundle_id=A, arguments=args.split(), kill_existing=True, start_suspended=False, environment={})
                await asyncio.sleep(2.2 if args.strip() else 9)
                open(f"{sys.argv[1]}/{name}.png", "wb").write(await cam.get_screenshot())
                print(name, pid, round(time.time() - t, 1), flush=True)
    finally:
        await tunnel.aclose()
asyncio.run(main())
