(() => {
  "use strict";

  const getClient = () => {
    if (!window.MGH_SUPABASE) {
      throw new Error("Supabase is not initialized.");
    }

    return window.MGH_SUPABASE;
  };

  window.MGH_DATA = {
    async getAvailability(roomId, checkIn, checkOut) {
      if (!window.MGH_CONFIG?.rooms?.[roomId]) {
        throw new RangeError("Unknown room identifier.");
      }

      if (!checkIn || !checkOut || checkOut <= checkIn) {
        return {
          roomId,
          checkIn,
          checkOut,
          status: "unavailable",
          verified: false,
        };
      }

      const { data, error } = await getClient().rpc(
        "get_room_availability",
        {
          p_room_id: roomId,
          p_check_in: checkIn,
          p_check_out: checkOut,
        }
      );

      if (error) {
        console.error("Supabase availability error:", error);
        throw error;
      }

      if (!data || !["available", "occupied", "unavailable"].includes(data.status)) {
        throw new Error("The availability service returned an invalid response.");
      }

      return {
        roomId,
        checkIn,
        checkOut,
        status: data.status,
        verified: true,
        nightlyRateXof:
          data.nightly_rate_xof == null
            ? null
            : Number(data.nightly_rate_xof),
        capacity: data.capacity == null ? null : Number(data.capacity),
      };
    },

    async getOccupiedPeriods() {
      const { data, error } = await getClient().rpc(
        "get_occupied_room_periods"
      );

      if (error) {
        console.error("Supabase occupied periods error:", error);
        throw error;
      }

      if (!Array.isArray(data)) {
        throw new Error("The occupied periods service returned an invalid response.");
      }

      return data.map((period) => {
        if (
          !period ||
          !window.MGH_CONFIG?.rooms?.[period.room_id] ||
          !/^\d{4}-\d{2}-\d{2}$/.test(period.check_in || "") ||
          !/^\d{4}-\d{2}-\d{2}$/.test(period.check_out || "") ||
          period.check_out <= period.check_in
        ) {
          throw new Error("The occupied periods service returned invalid dates.");
        }

        return {
          roomId: period.room_id,
          checkIn: period.check_in,
          checkOut: period.check_out,
        };
      });
    },

    async submitReservation(data) {
      if (!data || !window.MGH_CONFIG?.rooms?.[data.roomId]) {
        throw new Error("Invalid room selection.");
      }

      if (
        !data.arrivalDate ||
        !data.departureDate ||
        data.departureDate <= data.arrivalDate
      ) {
        throw new Error("Invalid reservation dates.");
      }

      const { data: result, error } = await getClient().rpc(
        "create_confirmed_reservation",
        {
          p_room_id: data.roomId,
          p_check_in: data.arrivalDate,
          p_check_out: data.departureDate,
          p_adults: Number(data.adults),
          p_children: Number(data.children),
          p_first_name: data.firstName.trim(),
          p_last_name: data.lastName.trim(),
          p_email: (data.email || "").trim(),
          p_phone: data.phone.trim(),
          p_country: data.country || null,
          p_arrival_time: data.estimatedArrivalTime || null,
          p_notes: data.specialRequests || null,
        }
      );

      if (error) {
        console.error("Supabase reservation error:", error);
        throw error;
      }

      if (
        !result ||
        result.status !== "confirmed" ||
        !result.reference ||
        !Number.isInteger(Number(result.nightly_rate_xof)) ||
        !Number.isInteger(Number(result.total_xof)) ||
        !Number.isInteger(Number(result.nights))
      ) {
        throw new Error("The reservation service returned an invalid confirmation.");
      }

      const totalXof = Number(result.total_xof);
      const hasPromotionDetails = result.normal_total_xof != null ||
        result.promotion_percent != null || result.discount_xof != null;
      const normalTotalXof = result.normal_total_xof == null
        ? totalXof
        : Number(result.normal_total_xof);
      const promotionPercent = result.promotion_percent == null
        ? 0
        : Number(result.promotion_percent);
      const discountXof = result.discount_xof == null
        ? 0
        : Number(result.discount_xof);

      if (
        !Number.isSafeInteger(totalXof) || totalXof < 0 ||
        !Number.isSafeInteger(normalTotalXof) || normalTotalXof < 0 ||
        !Number.isInteger(promotionPercent) || promotionPercent < 0 || promotionPercent > 100 ||
        !Number.isSafeInteger(discountXof) || discountXof < 0 ||
        (hasPromotionDetails && normalTotalXof - discountXof !== totalXof)
      ) {
        throw new Error("The reservation service returned invalid price details.");
      }

      return {
        reference: result.reference,
        submitted: true,
        localOnly: false,
        status: result.status,
        nightlyRateXof: Number(result.nightly_rate_xof),
        totalXof,
        normalTotalXof,
        promotionPercent,
        discountXof,
        nights: Number(result.nights),
        data,
      };
    },

    getTestimonials() {
      return this.getPublicTestimonials();
    },

    async getPublicTestimonials() {
      const { data, error } = await getClient()
        .from("testimonials")
        .select("author, rating, message, created_at")
        .eq("status", "approved")
        .order("created_at", { ascending: false });

      if (error) throw error;
      return Array.isArray(data) ? data : [];
    },

    async getPublicRoomReviews(roomId) {
      if (!window.MGH_CONFIG?.rooms?.[roomId]) {
        throw new RangeError("Unknown room identifier.");
      }
      const { data, error } = await getClient().rpc("get_public_room_reviews", {
        p_room_id: roomId,
      });
      if (error) throw error;
      const reviewCount = Number(data?.review_count);
      const averageRating = Number(data?.average_rating);
      if (
        !data || !Number.isSafeInteger(reviewCount) || reviewCount < 0 ||
        !Number.isFinite(averageRating) || averageRating < 0 || averageRating > 5 ||
        !Array.isArray(data.reviews)
      ) {
        throw new Error("The room review service returned an invalid response.");
      }
      return { reviewCount, averageRating, reviews: data.reviews };
    },

    async submitRoomReview(review) {
      const reservationReference = typeof review?.reservationReference === "string"
        ? review.reservationReference.trim()
        : "";
      const roomId = typeof review?.roomId === "string" ? review.roomId : "";
      const email = typeof review?.email === "string" ? review.email.trim() : "";
      const comment = typeof review?.comment === "string" ? review.comment.trim() : "";
      const rating = Number(review?.rating);
      if (
        !window.MGH_CONFIG?.rooms?.[roomId] ||
        !reservationReference || reservationReference.length > 100 ||
        !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254 ||
        !Number.isInteger(rating) || rating < 1 || rating > 5 ||
        comment.length < 15 || comment.length > 2000
      ) {
        throw new RangeError("Invalid room review details.");
      }
      const { data, error } = await getClient().rpc("submit_room_review", {
        p_room_id: roomId,
        p_reservation_reference: reservationReference,
        p_email: email,
        p_rating: rating,
        p_comment: comment,
      });
      if (error) throw error;
      if (data?.status !== "pending") {
        throw new Error("The review service did not confirm pending moderation.");
      }
      return data;
    },

    async submitTestimonial(data) {
      const author = typeof data?.author === "string" ? data.author.trim() : "";
      const message = typeof data?.message === "string" ? data.message.trim() : "";
      const rating = Number(data?.rating);

      if (
        !author ||
        author.length > 100 ||
        !Number.isInteger(rating) ||
        rating < 1 ||
        rating > 5 ||
        message.length < 15 ||
        message.length > 1000
      ) {
        throw new RangeError("Invalid testimonial details.");
      }

      const { error } = await getClient().rpc(
        "submit_public_testimonial",
        {
          p_author: author,
          p_rating: rating,
          p_message: message,
        }
      );

      if (error) throw error;
      return { success: true };
    },

    async isBookingAdmin() {
      const { data, error } = await getClient().rpc("is_mgh_booking_admin");
      if (error) throw error;
      return data === true;
    },

    async getAdminReservations() {
      const { data, error } = await getClient()
        .from("reservations")
        .select("*")
        .order("created_at", { ascending: false });

      if (error) throw error;
      return Array.isArray(data) ? data : [];
    },

    async cancelReservation(reservationId) {
      const { data, error } = await getClient().rpc(
        "admin_cancel_reservation",
        { p_reference: String(reservationId) }
      );

      if (error) throw error;
      return data;
    },

    async getAdminRooms() {
      const { data, error } = await getClient()
        .from("rooms")
        .select("id,name_fr,name_en,price_xof,capacity,active")
        .order("id", { ascending: true });

      if (error) throw error;
      return Array.isArray(data) ? data : [];
    },

    async getPublicRoomPrice(roomId) {
      if (!window.MGH_CONFIG?.rooms?.[roomId]) {
        throw new RangeError("Unknown room identifier.");
      }
      const { data, error } = await getClient()
        .from("rooms")
        .select("id,price_xof")
        .eq("id", roomId)
        .eq("active", true)
        .maybeSingle();
      if (error) throw error;
      const priceXof = Number(data?.price_xof);
      if (!data || data.price_xof == null || !Number.isSafeInteger(priceXof) || priceXof < 0) {
        throw new Error("The room price is not available.");
      }
      return priceXof;
    },

    async getApplicablePromotion(roomId, checkIn, checkOut) {
      const isValidDate = (value) => {
        if (!/^\d{4}-\d{2}-\d{2}$/.test(value || "")) return false;
        const parsed = new Date(`${value}T00:00:00Z`);
        return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value;
      };
      if (
        !window.MGH_CONFIG?.rooms?.[roomId] ||
        !isValidDate(checkIn) ||
        !isValidDate(checkOut) ||
        checkOut <= checkIn
      ) {
        return null;
      }

      const { data, error } = await getClient().rpc("get_applicable_promotion", {
        p_room_id: roomId,
        p_check_in: checkIn,
        p_check_out: checkOut,
      });
      if (error) throw error;
      if (data == null) return null;

      const discountPercent = Number(data.discount_percent);
      const lastNight = new Date(`${checkOut}T00:00:00Z`);
      lastNight.setUTCDate(lastNight.getUTCDate() - 1);
      const lastNightDate = lastNight.toISOString().slice(0, 10);
      if (
        data.room_id !== roomId ||
        !/^\d{4}-\d{2}-\d{2}$/.test(data.start_date || "") ||
        !/^\d{4}-\d{2}-\d{2}$/.test(data.end_date || "") ||
        !Number.isInteger(discountPercent) ||
        discountPercent < 1 || discountPercent > 100 ||
        data.start_date > checkIn || data.end_date < lastNightDate
      ) {
        throw new Error("The promotion service returned an invalid response.");
      }

      return {
        roomId,
        discountPercent,
        startDate: data.start_date,
        endDate: data.end_date,
      };
    },

    async getRoomPromotionQuote(roomId, checkIn, checkOut) {
      if (!window.MGH_CONFIG?.rooms?.[roomId]) {
        throw new RangeError("Unknown room identifier.");
      }
      const { data, error } = await getClient().rpc("get_room_promotion_quote", {
        p_room_id: roomId,
        p_check_in: checkIn,
        p_check_out: checkOut,
      });
      if (error) throw error;
      if (data == null) return null;
      const normalTotalXof = Number(data.normal_total_xof);
      const totalXof = Number(data.total_xof);
      const discountXof = Number(data.discount_xof);
      const promotionPercent = Number(data.promotion_percent);
      const nights = Number(data.nights);
      if (
        data.room_id !== roomId || !Number.isSafeInteger(normalTotalXof) || normalTotalXof < 0 ||
        !Number.isSafeInteger(totalXof) || totalXof < 0 ||
        !Number.isSafeInteger(discountXof) || discountXof < 0 ||
        !Number.isInteger(promotionPercent) || promotionPercent < 0 || promotionPercent > 100 ||
        !Number.isInteger(nights) || nights < 1 || normalTotalXof - discountXof !== totalXof ||
        (promotionPercent === 0 && (discountXof !== 0 || data.promotion != null)) ||
        (promotionPercent > 0 && (!data.promotion || Number(data.promotion.discount_percent) !== promotionPercent))
      ) {
        throw new Error("The room promotion quote service returned inconsistent totals.");
      }
      return {
        roomId,
        nights,
        normalTotalXof,
        totalXof,
        discountXof,
        promotionPercent,
        promotion: data.promotion,
      };
    },

    async setRoomPrice(roomId, priceXof) {
      const { data, error } = await getClient().rpc("admin_set_room_price", {
        p_room_id: roomId,
        p_price_xof: Number(priceXof),
      });
      if (error) throw error;
      return data;
    },

    async getPromotions() {
      const { data, error } = await getClient()
        .from("room_promotions")
        .select("id,room_id,name,discount_percent,start_date,end_date,active,created_at")
        .order("start_date", { ascending: true });
      if (error) throw error;
      return Array.isArray(data) ? data : [];
    },

    async savePromotion(promotion) {
      const { data, error } = await getClient().rpc("admin_save_promotion", {
        p_id: promotion.id ? Number(promotion.id) : null,
        p_room_id: promotion.roomId || null,
        p_name: promotion.name,
        p_discount_percent: Number(promotion.discountPercent),
        p_start_date: promotion.startDate,
        p_end_date: promotion.endDate,
        p_active: promotion.active,
      });
      if (error) throw error;
      return data;
    },

    async deletePromotion(promotionId) {
      const { error } = await getClient().rpc("admin_delete_promotion", {
        p_id: Number(promotionId),
      });
      if (error) throw error;
      return true;
    },

    async getReservationStatistics() {
      const { data, error } = await getClient().rpc("admin_reservation_statistics");
      if (error) throw error;
      return data || {};
    },

    async getAdminTestimonials() {
      const { data, error } = await getClient()
        .from("testimonials")
        .select("id, author, rating, message, status, created_at")
        .order("created_at", { ascending: false });

      if (error) throw error;
      return Array.isArray(data) ? data : [];
    },

    async getAdminRoomReviews() {
      const { data, error } = await getClient().rpc("admin_list_room_reviews");
      if (error) throw error;
      if (!Array.isArray(data)) {
        throw new Error("The administrator review service returned an invalid response.");
      }
      return data;
    },

    async setRoomReviewStatus(id, status) {
      if (!Number.isSafeInteger(Number(id)) || !["approved", "rejected"].includes(status)) {
        throw new RangeError("Invalid room review moderation request.");
      }
      const { data, error } = await getClient().rpc("admin_set_room_review_status", {
        p_review_id: Number(id),
        p_status: status,
      });
      if (error) throw error;
      return data;
    },

    async updateRoomReview(id, rating, comment) {
      const normalizedComment = typeof comment === "string" ? comment.trim() : "";
      if (
        !Number.isSafeInteger(Number(id)) || !Number.isInteger(Number(rating)) ||
        Number(rating) < 1 || Number(rating) > 5 ||
        normalizedComment.length < 15 || normalizedComment.length > 2000
      ) {
        throw new RangeError("Invalid room review details.");
      }
      const { data, error } = await getClient().rpc("admin_update_room_review", {
        p_review_id: Number(id),
        p_rating: Number(rating),
        p_comment: normalizedComment,
      });
      if (error) throw error;
      return data;
    },

    async deleteRoomReview(id) {
      if (!Number.isSafeInteger(Number(id))) {
        throw new RangeError("Invalid room review identifier.");
      }
      const { data, error } = await getClient().rpc("admin_delete_room_review", {
        p_review_id: Number(id),
      });
      if (error) throw error;
      return data;
    },

    async saveAdminTestimonial(testimonial) {
      const client = getClient();
      const values = {
        author: testimonial.author.trim(),
        rating: Number(testimonial.rating),
        message: testimonial.message.trim(),
      };
      const query = testimonial.id
        ? client.from("testimonials").update(values).eq("id", testimonial.id)
        : client.from("testimonials").insert({ ...values, status: "pending" });
      const { data, error } = await query
        .select("id, author, rating, message, status, created_at")
        .single();

      if (error) throw error;
      return data;
    },

    async setTestimonialStatus(id, status) {
      const { data, error } = await getClient()
        .from("testimonials")
        .update({ status })
        .eq("id", id)
        .select("id, author, rating, message, status, created_at")
        .single();

      if (error) throw error;
      return data;
    },

    async deleteTestimonial(id) {
      const { error } = await getClient()
        .from("testimonials")
        .delete()
        .eq("id", id);

      if (error) throw error;
      return true;
    },
  };
})();
