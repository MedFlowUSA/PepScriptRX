import { useEffect, useState, type CSSProperties } from 'react';
import './GintoChristmas.css';

const CHRISTMAS_START = Date.parse('2026-12-18T08:00:00Z');
const CHRISTMAS_END = Date.parse('2026-12-28T08:00:00Z');

function isGintoChristmasActive(now = Date.now()) {
  return now >= CHRISTMAS_START && now < CHRISTMAS_END;
}

export default function GintoChristmas() {
  const [active, setActive] = useState(isGintoChristmasActive);

  useEffect(() => {
    let timer: number;
    const refresh = () => {
      window.clearTimeout(timer);
      const now = Date.now();
      setActive(isGintoChristmasActive(now));
      const boundary = now < CHRISTMAS_START ? CHRISTMAS_START : CHRISTMAS_END;
      if (now < CHRISTMAS_END) timer = window.setTimeout(refresh, Math.min(boundary - now, 60_000));
    };
    refresh();
    window.addEventListener('focus', refresh);
    return () => {
      window.clearTimeout(timer);
      window.removeEventListener('focus', refresh);
    };
  }, []);

  if (!active) return null;

  return (
    <>
      <aside className="ginto-christmas-banner" aria-label="Ginto Christmas offer">
        <div className="ginto-christmas-lights" aria-hidden="true">
          {Array.from({ length: 24 }, (_, i) => <i key={i} />)}
        </div>
        <span className="ginto-christmas-star" aria-hidden="true">&#10022;</span>
        <div>
          <strong>Merry Christmas from Ginto</strong>
          <p>Enjoy 30% off products with code <b>CHRISTMAS30</b> through December 27.</p>
        </div>
        <a href="#ginto-products">Shop the collection</a>
      </aside>
      <div className="ginto-christmas-snow" aria-hidden="true">
        {Array.from({ length: 28 }, (_, i) => (
          <span key={i} style={{
            left: `${(i * 37) % 100}%`,
            '--fall-duration': `${12 + (i % 8) * 1.5}s`,
            '--fall-delay': `${-i * 1.3}s`,
            '--flake-size': `${9 + (i % 4) * 3}px`,
            '--flake-drift': `${i % 2 ? 30 : -30}px`,
          } as CSSProperties}>&#10052;</span>
        ))}
      </div>
    </>
  );
}
