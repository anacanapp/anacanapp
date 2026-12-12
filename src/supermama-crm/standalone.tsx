// Standalone web entry for super.anacan.az (Supermama CRM). Built by vite.supermama.config.ts into dist-supermama;
// never part of the consumer app or native bundles. Same globals as src/main.tsx.
import '../lib/polyfills';
import '../index.css';
import './crm.css';
import { createRoot } from 'react-dom/client';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import CrmApp from './App';
import { crmBackendConfig, getCrmClient } from './client';

const element = document.getElementById('root');
if (!element) throw new Error('SUPERMAMA_CRM_ROOT_MISSING');
const queries = new QueryClient({ defaultOptions: { queries: { retry: 1, refetchOnWindowFocus: true } } });
createRoot(element).render(
  <QueryClientProvider client={queries}>
    <CrmApp client={getCrmClient()} apikey={crmBackendConfig(import.meta.env).key} />
  </QueryClientProvider>,
);
