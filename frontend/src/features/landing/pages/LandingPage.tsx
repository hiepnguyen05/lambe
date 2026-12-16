import { useCallback, useState } from 'react';
import { AppDownloadModal } from '../components/AppDownloadModal';
import { AppDownloadSection } from '../components/AppDownloadSection';
import { FaqSection } from '../components/FaqSection';
import { FeaturesBentoSection } from '../components/FeaturesBentoSection';
import { HeroSection } from '../components/HeroSection';
import { HowItWorksSection } from '../components/HowItWorksSection';
import { LandingFooter } from '../components/LandingFooter';
import { LandingHeader } from '../components/LandingHeader';
import { ProviderRecruitmentSection } from '../components/ProviderRecruitmentSection';
import { ServicesShowcaseSection } from '../components/ServicesShowcaseSection';
import { TrustVerificationSection } from '../components/TrustVerificationSection';

export function LandingPage() {
  const [downloadModal, setDownloadModal] = useState<{
    open: boolean;
    source: 'customer' | 'provider';
  }>({ open: false, source: 'customer' });

  const handleOpenDownload = useCallback((source: 'customer' | 'provider' = 'customer') => {
    setDownloadModal({ open: true, source });
  }, []);

  const handleCloseDownload = useCallback(() => {
    setDownloadModal((prev) => ({ ...prev, open: false }));
  }, []);

  return (
    <div className="min-h-screen bg-surface text-on-surface flex flex-col">
      <LandingHeader onOpenDownload={handleOpenDownload} />

      <main className="flex-1">
        <HeroSection onOpenDownload={handleOpenDownload} />
        <ServicesShowcaseSection onOpenDownload={handleOpenDownload} />
        <HowItWorksSection />
        <FeaturesBentoSection />
        <ProviderRecruitmentSection onOpenDownload={handleOpenDownload} />
        <TrustVerificationSection />
        <AppDownloadSection onOpenDownload={handleOpenDownload} />
        <FaqSection />
      </main>

      <LandingFooter onOpenDownload={handleOpenDownload} />

      <AppDownloadModal
        isOpen={downloadModal.open}
        source={downloadModal.source}
        onClose={handleCloseDownload}
      />
    </div>
  );
}
