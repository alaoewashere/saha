import type { NextConfig } from 'next';

const nextConfig: NextConfig = {
  agentRules: false,
  devIndicators: false,
  transpilePackages: ['@saha/localization', '@saha/media-scanner', '@saha/ui'],
};

export default nextConfig;
