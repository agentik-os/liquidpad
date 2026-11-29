/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  // Fully static site, served by Cloudflare Pages.
  output: "export",
  images: { unoptimized: true },
};

export default nextConfig;
