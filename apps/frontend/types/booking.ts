export type Booking = {
  bookingId: number;
  customerName: string;
  serviceName: string;
  bookingDate: string;
  startTime: string;
  status: "pending" | "confirmed" | "cancelled" | "completed" | "rescheduled";
  trackingCode: string;
  endTime?: string;
  locationId?: number;
  locationName?: string | null;
  serviceId?: number;
  tenantSlug?: string;
  customerNotes?: string | null;
  notes?: string | null;
  internalNote?: string | null;
};
