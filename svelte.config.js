/** @type {import('@sveltejs/kit').Config} */
const config = {
	kit: {
		adapter: (await import('@sveltejs/adapter-auto')).default()
	}
};

export default config;
