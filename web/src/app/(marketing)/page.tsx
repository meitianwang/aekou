export default function Home() {
  return (
    <main className="flex min-h-screen flex-col items-center justify-center p-8 text-center">
      <h1 className="text-5xl font-bold tracking-tight">Aekou</h1>
      <p id="about" className="mt-4 max-w-xl text-xl text-gray-500">
        A local, client-only audio workspace for your voice library, playback,
        and history.
      </p>
      <a
        href="#about"
        className="mt-8 rounded-lg bg-black px-6 py-3 text-white hover:bg-gray-800"
      >
        Learn more
      </a>
    </main>
  );
}
