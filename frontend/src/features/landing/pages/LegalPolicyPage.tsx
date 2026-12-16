import { useEffect } from 'react';
import { Link } from 'react-router-dom';
import { ArrowLeft, ShieldCheck } from 'lucide-react';
import { ROUTES } from '../../../app/routes';
import { LEGAL_DOCUMENTS } from '../data/landing-content';
import { LandingFooter } from '../components/LandingFooter';

interface LegalPolicyPageProps {
  documentKey: 'privacy' | 'terms';
}

export function LegalPolicyPage({ documentKey }: LegalPolicyPageProps) {
  const doc = LEGAL_DOCUMENTS[documentKey];
  const otherKey = documentKey === 'privacy' ? 'terms' : 'privacy';
  const otherRoute =
    documentKey === 'privacy' ? ROUTES.PUBLIC.TERMS : ROUTES.PUBLIC.PRIVACY;

  useEffect(() => {
    window.scrollTo({ top: 0 });
  }, [documentKey]);

  return (
    <div className="min-h-screen bg-surface text-on-surface flex flex-col">
      <header className="sticky top-0 z-30 border-b border-surface-variant/60 bg-white/90 backdrop-blur-xl">
        <div className="landing-container flex h-16 items-center justify-between">
          <Link to={ROUTES.PUBLIC.HOME} className="inline-flex items-center gap-2.5">
            <img src="/lambe-logo.svg" alt="Lambe" width={34} height={34} className="h-8 w-8 rounded-lg" />
            <span className="text-base font-extrabold text-on-surface">Lambe</span>
          </Link>
          <Link
            to={ROUTES.PUBLIC.HOME}
            className="inline-flex items-center gap-1.5 rounded-full border border-slate-200 bg-white px-4 py-2 text-xs font-semibold text-slate-700 transition-colors hover:border-primary/40 hover:text-primary"
          >
            <ArrowLeft className="h-3.5 w-3.5" />
            <span>Về trang chủ</span>
          </Link>
        </div>
      </header>

      <main className="flex-1 py-12 sm:py-16">
        <div className="mx-auto max-w-3xl px-4 sm:px-6">
          <div className="rounded-3xl border border-surface-variant/60 bg-white p-6 shadow-card sm:p-10">
            <div className="inline-flex items-center gap-1.5 rounded-full bg-brand-50 px-3 py-1 text-xs font-semibold text-primary">
              <ShieldCheck className="h-3.5 w-3.5" />
              <span>{doc.updatedAt}</span>
            </div>
            <h1 className="mt-4 text-2xl font-extrabold tracking-tight text-on-surface sm:text-3xl">
              {doc.title}
            </h1>
            <p className="mt-3 text-sm leading-relaxed text-slate-600 sm:text-base">
              {doc.intro}
            </p>

            <div className="mt-8 space-y-6 border-t border-slate-100 pt-8">
              {doc.sections.map((section) => (
                <section key={section.heading}>
                  <h2 className="text-base font-bold text-on-surface sm:text-lg">
                    {section.heading}
                  </h2>
                  <p className="mt-2 text-sm leading-relaxed text-slate-600">
                    {section.body}
                  </p>
                </section>
              ))}
            </div>

            <div className="mt-10 flex flex-wrap items-center justify-between gap-4 border-t border-slate-100 pt-6">
              <Link
                to={otherRoute}
                className="text-sm font-semibold text-primary hover:text-primary-container"
              >
                Xem thêm: {LEGAL_DOCUMENTS[otherKey].title} →
              </Link>
              <Link
                to={ROUTES.PUBLIC.HOME}
                className="rounded-full bg-primary px-5 py-2.5 text-sm font-semibold text-white transition-colors hover:bg-primary-container"
              >
                Quay lại Lambe
              </Link>
            </div>
          </div>
        </div>
      </main>

      <LandingFooter />
    </div>
  );
}
