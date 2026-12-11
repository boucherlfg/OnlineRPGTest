# Headless Godot game server (see scenes/server.tscn).
FROM barichello/godot-ci:4.3

WORKDIR /app
COPY . .
RUN godot --headless --path . --import || true

EXPOSE 8080
CMD ["godot", "--headless", "--path", "/app", "res://scenes/server.tscn"]
