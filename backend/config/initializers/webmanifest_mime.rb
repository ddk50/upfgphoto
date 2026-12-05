# PWA の manifest (frontend/public/manifest.webmanifest → public/) を正しい Content-Type で配る。
# Rack::Mime は .webmanifest を知らず application/octet-stream になり、ブラウザが manifest として
# 扱わないことがある。public/ の静的配信 (ActionDispatch::Static) は Rack::Mime を引くのでここに足す
Rack::Mime::MIME_TYPES[".webmanifest"] = "application/manifest+json"
