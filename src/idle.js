// Exit after a quiet period. The menu bar app sets T3K_IDLE_EXIT_MS so a server it started on demand
// does not live all day; `npm start` / start.command never set it and run until stopped.

export function createIdleExit({ ms, onIdle }) {
  let last = Date.now();
  let done = false;
  const timer = setInterval(() => {
    if (!done && Date.now() - last >= ms) {
      done = true;
      clearInterval(timer);
      onIdle();
    }
  }, Math.max(50, Math.min(ms / 4, 30_000)));
  timer.unref?.();
  return {
    touch() { last = Date.now(); },
    stop() { done = true; clearInterval(timer); },
  };
}
