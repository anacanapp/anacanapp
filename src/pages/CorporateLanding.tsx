import { useEffect } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import { corpCodeFromUrl, savePendingCorp } from '@/lib/corporate';

/** /sirket/:code and /sirket?kod= — the company QR link. Saves the code; CorporateRedeemer joins after sign-in. */
export default function CorporateLanding() {
  const location = useLocation();
  const navigate = useNavigate();
  useEffect(() => {
    const code = corpCodeFromUrl(`${location.pathname}${location.search}`);
    if (code) savePendingCorp(code);
    navigate('/', { replace: true });
  }, [location.pathname, location.search, navigate]);
  return null;
}
