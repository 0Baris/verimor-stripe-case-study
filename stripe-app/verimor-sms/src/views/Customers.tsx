import { Box, ContextView } from "@stripe/ui-extension-sdk/ui";
import type { ExtensionContextValue } from "@stripe/ui-extension-sdk/context";

const Customers = (_props: ExtensionContextValue) => (
  <ContextView title="Verimor SMS">
    <Box>Verimor müşteri görünümü hazır.</Box>
  </ContextView>
);

export default Customers;
