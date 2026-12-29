"""Serves a page that plays two songs the way Spotify's website does, for trying Cay on a test Mac."""
import http.server, io, math, struct, wave

sound = io.BytesIO()
with wave.open(sound, "wb") as out:
    out.setnchannels(1); out.setsampwidth(2); out.setframerate(8000)
    out.writeframes(b"".join(struct.pack("<h", int(2000 * math.sin(i / 5))) for i in range(8000 * 90)))
PAGE = b"""<!doctype html><title>Player</title><body style="background:#1db954;font:40px sans-serif"><h1 id=t>Click to play</h1>
<audio id=a src=/sound.wav></audio><script>
let songs = ["First Song", "Second Song"], n = 0
function show() { t.textContent = songs[n]; navigator.mediaSession.metadata = new MediaMetadata({title: songs[n], artist: "Web Artist",
  artwork: [{src: "/cover.png", sizes: "512x512", type: "image/png"}]}) }
function step() { n = 1 - n; a.currentTime = 0; show() }
navigator.mediaSession.setActionHandler("play", () => a.play()); navigator.mediaSession.setActionHandler("pause", () => a.pause())
navigator.mediaSession.setActionHandler("nexttrack", step); navigator.mediaSession.setActionHandler("previoustrack", step)
a.onpause = () => t.textContent = "Paused"
onclick = () => { a.play(); show() }
</script>"""

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body, kind = {"/sound.wav": (sound.getvalue(), "audio/wav"), "/cover.png": (open("shots/icon.png", "rb").read(), "image/png")}.get(self.path, (PAGE, "text/html"))
        start, end = 0, len(body) - 1
        asked = self.headers.get("Range")
        if asked:
            first, _, last = asked.removeprefix("bytes=").partition("-")
            start, end = int(first or 0), min(end, int(last or end))
        self.send_response(206 if asked else 200)
        if asked: self.send_header("Content-Range", f"bytes {start}-{end}/{len(body)}")
        for name, value in (("Content-Type", kind), ("Accept-Ranges", "bytes"), ("Content-Length", str(end - start + 1))): self.send_header(name, value)
        self.end_headers()
        self.wfile.write(body[start:end + 1])
    def log_message(self, *a): pass

http.server.ThreadingHTTPServer(("127.0.0.1", 8123), Handler).serve_forever()
