import {
  Box,
  Button,
  ContextView,
  Inline,
  Link,
  TextField,
} from "@stripe/ui-extension-sdk/ui";
import type { ExtensionContextValue } from "@stripe/ui-extension-sdk/context";
import fetchStripeSignature from "@stripe/ui-extension-sdk/signature";
import { useEffect, useState } from "react";

import BrandIcon from "../../brand_icon.png";

const Home = ({ userContext, environment }: ExtensionContextValue) => {
  const backendUrl = environment.constants.API_BASE.replace(/\/$/, "");
  const portalUrl = environment.constants.PORTAL_BASE;
  const [connected, setConnected] = useState(false);
  const accountId = userContext?.account?.id || "Stripe account bekleniyor";
  const [linkCode, setLinkCode] = useState("");
  const [status, setStatus] = useState(connected ? "Stripe hesabı bağlı" : "Stripe hesabı bekleniyor");
  const [pending, setPending] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    const loadStatus = async () => {
      if (!userContext?.account?.id) return;

      try {
        const payload = { user_id: userContext.id, account_id: userContext.account.id };
        const signature = await fetchStripeSignature();
        const response = await fetch(`${backendUrl}/api/v1/stripe/ui/status`, {
          method: "POST",
          headers: { "Content-Type": "application/json", "Stripe-Signature": signature },
          body: JSON.stringify(payload),
        });
        if (response.ok) {
          setConnected(true);
          setStatus("Stripe hesabı bağlı");
        }
      } catch (_error) {
        // The unlinked state is the expected first-install state.
      }
    };

    void loadStatus();
  }, [backendUrl, userContext?.account?.id]);

  const linkAccount = async () => {
    if (!userContext?.account?.id || !/^\d{6}$/.test(linkCode)) {
      setError("6 haneli bağlantı kodu girin.");
      return;
    }

    setPending(true);
    setError("");
    try {
      const payload = {
        link_code: linkCode,
        livemode: !userContext.isSandbox,
        user_id: userContext.id,
        account_id: userContext.account.id,
      };
      const signature = await fetchStripeSignature({
        link_code: linkCode,
        livemode: !userContext.isSandbox,
      });
      const response = await fetch(`${backendUrl}/api/v1/stripe/ui/link`, {
        method: "POST",
        headers: { "Content-Type": "application/json", "Stripe-Signature": signature },
        body: JSON.stringify(payload),
      });
      if (!response.ok) throw new Error("link_failed");
      setConnected(true);
      setStatus("Stripe hesabı bağlı");
      setLinkCode("");
    } catch (_error) {
      setError("Bağlantı kurulamadı. Kodu ve tunnel adresini kontrol edin.");
    } finally {
      setPending(false);
    }
  };

  return (
    <ContextView
      title="Verimor SMS"
      brandColor="#635BFF"
      brandIcon={BrandIcon}
      externalLink={{ label: "Verimor portalını aç", href: `${portalUrl}/login` }}
    >
      <Box css={{ stack: "y", rowGap: "large" }}>
        <Box css={{ font: "heading" }}>Verimor entegrasyonu</Box>
        <Box>
          Stripe hesabı: <Inline css={{ fontFamily: "monospace" }}>{accountId}</Inline>
        </Box>
        <Box>Durum: {status}</Box>
        {!connected && (
          <Box css={{ stack: "y", rowGap: "small" }}>
            <TextField
              label="Portal bağlantı kodu"
              value={linkCode}
              onChange={(event) => setLinkCode(event.target.value.replace(/\D/g, "").slice(0, 6))}
              placeholder="482913"
            />
            <Button onPress={linkAccount} pending={pending}>Verimor’a bağla</Button>
            {error && <Box css={{ color: "critical" }}>{error}</Box>}
          </Box>
        )}
        <Box css={{ color: "secondary" }}>
          Ödeme event’leri Rails backend’de işlenir, SMS teslimatı Verimor mock provider ile simüle edilir.
        </Box>
        <Link external href={`${portalUrl}/login`}>
          Stripe’ı entegre et / entegrasyonu yönet
        </Link>
      </Box>
    </ContextView>
  );
};

export default Home;
