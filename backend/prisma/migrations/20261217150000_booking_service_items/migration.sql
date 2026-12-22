-- Add immutable initial booking line items. Legacy orders retain their existing
-- snapshots; do not reconstruct historical prices/durations after add-ons.
CREATE TABLE "service_order_items" (
  "id" TEXT NOT NULL,
  "orderId" TEXT NOT NULL,
  "providerServiceId" TEXT NOT NULL,
  "serviceId" TEXT NOT NULL,
  "categoryId" TEXT NOT NULL,
  "serviceName" TEXT NOT NULL,
  "priceAmount" INTEGER NOT NULL,
  "durationMinutes" INTEGER NOT NULL,
  "currencyCode" TEXT NOT NULL,
  CONSTRAINT "service_order_items_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "service_order_items_orderId_fkey" FOREIGN KEY ("orderId") REFERENCES "service_orders"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "service_order_items_providerServiceId_fkey" FOREIGN KEY ("providerServiceId") REFERENCES "provider_services"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "service_order_items_orderId_serviceId_key" ON "service_order_items"("orderId", "serviceId");
CREATE INDEX "service_order_items_providerServiceId_idx" ON "service_order_items"("providerServiceId");
CREATE INDEX "service_order_items_serviceId_idx" ON "service_order_items"("serviceId");
