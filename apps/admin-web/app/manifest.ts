import type { MetadataRoute } from 'next';

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: 'SAHA Super Admin',
    short_name: 'SAHA',
    description: 'SAHA football field operations.',
    start_url: '/',
    display: 'standalone',
    background_color: '#F7F9F7',
    theme_color: '#147D52',
    icons: [
      {
        src: '/icon.svg',
        sizes: 'any',
        type: 'image/svg+xml',
        purpose: 'any',
      },
    ],
  };
}
