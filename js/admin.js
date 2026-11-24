(() => {
  "use strict";

  const root = document.querySelector("[data-admin-root]");
  const loginForm = root?.querySelector("[data-admin-login]");
  const passwordToggle = loginForm?.querySelector("[data-password-toggle]");
  if (passwordToggle) {
    const passwordInput = loginForm.elements.password;
    const isEnglishPage = document.documentElement.lang.toLowerCase().startsWith("en");
    const showLabel = isEnglishPage ? "Show password" : "Afficher le mot de passe";
    const hideLabel = isEnglishPage ? "Hide password" : "Masquer le mot de passe";
    passwordToggle.addEventListener("click", () => {
      const showPassword = passwordInput.type === "password";
      passwordInput.type = showPassword ? "text" : "password";
      passwordToggle.setAttribute("aria-pressed", String(showPassword));
      passwordToggle.setAttribute("aria-label", showPassword ? hideLabel : showLabel);
      passwordToggle.querySelectorAll("[data-eye-open]").forEach((icon) => {
        icon.hidden = showPassword;
      });
      passwordToggle.querySelectorAll("[data-eye-closed]").forEach((icon) => {
        icon.hidden = !showPassword;
      });
    });
  }
  if (!root || !window.MGH_SUPABASE || !window.MGH_DATA || !window.MGH_CONFIG) return;

  const isEnglish = document.documentElement.lang.toLowerCase().startsWith("en");
  const locale = isEnglish ? "en-GB" : "fr-FR";
  const client = window.MGH_SUPABASE;
  const labels = isEnglish
    ? {
        loading: "Loading dashboard…",
        authRequired: "Sign in with the authorized administrator account.",
        notAdmin: "This account is not authorized to access the dashboard.",
        verificationFailed: "Administrator access could not be verified. Please try again.",
        loginFailed: "Sign-in failed. Check your credentials and try again.",
        loadFailed: "Dashboard data could not be loaded.",
        saved: "Changes saved.",
        actionFailed: "The action could not be completed.",
        confirmCancel: "Cancel this confirmed booking and release its dates?",
        confirmDelete: "Delete this testimonial permanently?",
        emptyName: "Name not provided",
        empty: "—",
        statuses: { pending: "Pending", confirmed: "Confirmed", rejected: "Rejected", cancelled: "Cancelled", approved: "Approved" },
        cancel: "Cancel booking",
        details: "Details",
        edit: "Edit",
        approve: "Approve",
        hide: "Reject / hide",
        reapprove: "Approve again",
        remove: "Delete",
        editTitle: "Edit testimonial",
        newTitle: "New testimonial",
        cancelEdit: "Cancel edit",
        dateRange: "Dates",
        nights: "Nights",
        adults: "adults",
        children: "children",
        email: "Email",
        phone: "Phone",
        country: "Country",
        arrivalTime: "Arrival time",
        notes: "Notes",
        created: "Created",
        guests: "Guests",
        total: "Total",
        status: "Status",
        room: "Room",
        reference: "Reference",
        name: "Guest",
        checkIn: "Check-in",
        checkOut: "Check-out",
        rating: "Rating",
        roomReviewDeleteConfirm: "Delete this room review permanently?",
        roomReviewEditTitle: "Edit room review",
        reviewGuest: "Guest",
        reviewRoom: "Room",
        reviewBooking: "Booking",
        reviewDates: "Stay dates",
        noRoomReviews: "No reservation-linked reviews match this status.",
      }
    : {
        loading: "Chargement du tableau de bord…",
        authRequired: "Connectez-vous avec le compte administrateur autorisé.",
        notAdmin: "Ce compte n’est pas autorisé à accéder au tableau de bord.",
        verificationFailed: "Les droits administrateur n’ont pas pu être vérifiés. Réessayez.",
        loginFailed: "Connexion impossible. Vérifiez vos identifiants et réessayez.",
        loadFailed: "Les données du tableau de bord n’ont pas pu être chargées.",
        saved: "Modifications enregistrées.",
        actionFailed: "L’action n’a pas pu être effectuée.",
        confirmCancel: "Annuler cette réservation confirmée et libérer ses dates ?",
        confirmDelete: "Supprimer définitivement ce témoignage ?",
        emptyName: "Nom non renseigné",
        empty: "—",
        statuses: { pending: "En attente", confirmed: "Confirmée", rejected: "Refusée", cancelled: "Annulée", approved: "Approuvé" },
        cancel: "Annuler",
        details: "Détails",
        edit: "Modifier",
        approve: "Approuver",
        hide: "Refuser / masquer",
        reapprove: "Approuver à nouveau",
        remove: "Supprimer",
        editTitle: "Modifier le témoignage",
        newTitle: "Nouveau témoignage",
        cancelEdit: "Annuler la modification",
        dateRange: "Dates",
        nights: "Nuits",
        adults: "adultes",
        children: "enfants",
        email: "E-mail",
        phone: "Téléphone",
        country: "Pays",
        arrivalTime: "Heure d’arrivée",
        notes: "Notes",
        created: "Créée le",
        guests: "Voyageurs",
        total: "Montant",
        status: "Statut",
        room: "Chambre",
        reference: "Référence",
        name: "Client",
        checkIn: "Arrivée",
        checkOut: "Départ",
        rating: "Note",
        roomReviewDeleteConfirm: "Supprimer définitivement cet avis de chambre ?",
        roomReviewEditTitle: "Modifier un avis de chambre",
        reviewGuest: "Client",
        reviewRoom: "Chambre",
        reviewBooking: "Réservation",
        reviewDates: "Dates du séjour",
        noRoomReviews: "Aucun avis lié à une réservation ne correspond à ce statut.",
      };

  const loginSection = root.querySelector("[data-admin-login-section]");
  const loginStatus = root.querySelector("[data-admin-login-status]");
  const dashboard = root.querySelector("[data-admin-dashboard]");
  const statusMessage = root.querySelector("[data-admin-status]");
  const reservationRows = root.querySelector("[data-reservation-rows]");
  const reservationEmpty = root.querySelector("[data-reservation-empty]");
  const testimonialList = root.querySelector("[data-admin-testimonial-list]");
  const testimonialEmpty = root.querySelector("[data-testimonial-empty]");
  const testimonialEditor = root.querySelector("[data-testimonial-editor]");
  const roomReviewList = root.querySelector("[data-admin-room-review-list]");
  const roomReviewEmpty = root.querySelector("[data-room-review-empty]");
  const roomReviewSummaries = root.querySelector("[data-room-review-summaries]");
  const roomReviewEditor = root.querySelector("[data-room-review-editor]");
  const reservationDialog = root.querySelector("[data-reservation-dialog]");
  const reservationDetail = root.querySelector("[data-reservation-detail]");
  let reservations = [];
  let testimonials = [];
  let roomReviews = [];
  let rooms = [];
  let promotions = [];
  let occupiedPeriods = [];
  let statistics = {};
  let adminUser = null;
  let verifyingUserId = null;

  const announce = (message, isError = false) => {
    statusMessage.textContent = message;
    statusMessage.dataset.state = isError ? "error" : "success";
  };

  const formatDate = (value) => {
    if (!value) return labels.empty;
    const date = new Date(`${value.slice(0, 10)}T00:00:00Z`);
    return Number.isNaN(date.getTime())
      ? labels.empty
      : new Intl.DateTimeFormat(locale, { dateStyle: "medium", timeZone: "UTC" }).format(date);
  };

  const formatMoney = (value) =>
    `${new Intl.NumberFormat(locale).format(Number(value) || 0)} FCFA`;

  const getRoomName = (roomId) => {
    const room = window.MGH_CONFIG.rooms[roomId];
    return room ? (isEnglish ? room.nameEn : room.nameFr) : roomId || labels.empty;
  };

  const addDetail = (term, value) => {
    const row = document.createElement("div");
    const dt = document.createElement("dt");
    const dd = document.createElement("dd");
    dt.textContent = term;
    dd.textContent = value == null || value === "" ? labels.empty : String(value);
    row.append(dt, dd);
    reservationDetail.append(row);
  };

  const updateStatistics = () => {
    const count = (status) => reservations.filter((item) => item.status === status).length;
    root.querySelector("[data-stat-total]").textContent = String(reservations.length);
    root.querySelector("[data-stat-confirmed]").textContent = String(count("confirmed"));
    root.querySelector("[data-stat-cancelled]").textContent = String(count("cancelled"));
    root.querySelector("[data-stat-occupancy]").textContent =
      `${Number(statistics.occupied_room_percent) || 0}%`;
    root.querySelector("[data-stat-revenue]").textContent = formatMoney(
      statistics.confirmed_revenue_xof ?? reservations
        .filter((item) => item.status === "confirmed")
        .reduce((sum, item) => sum + (Number(item.total_xof) || 0), 0)
    );
    root.querySelector("[data-stat-testimonials]").textContent = String(
      testimonials.filter((item) => item.status === "pending").length +
      roomReviews.filter((item) => item.status === "pending").length
    );
  };

  const showReservationDetails = (reservation) => {
    reservationDetail.replaceChildren();
    [
      [labels.reference, reservation.reference],
      [labels.name, `${reservation.first_name || ""} ${reservation.last_name || ""}`.trim()],
      [labels.email, reservation.email],
      [labels.phone, reservation.phone],
      [labels.room, getRoomName(reservation.room_id)],
      [labels.checkIn, formatDate(reservation.check_in)],
      [labels.checkOut, formatDate(reservation.check_out)],
      [labels.nights, Number.isInteger(Number(reservation.nights)) ? reservation.nights : Math.max(0, Math.round((new Date(`${reservation.check_out}T00:00:00Z`) - new Date(`${reservation.check_in}T00:00:00Z`)) / 86400000))],
      [labels.adults, reservation.adults],
      [labels.children, reservation.children],
      [labels.total, formatMoney(reservation.total_xof)],
      [labels.country, reservation.country],
      [labels.arrivalTime, reservation.arrival_time],
      [labels.notes, reservation.notes],
      [labels.status, labels.statuses[reservation.status] || reservation.status],
      [labels.created, formatDate(reservation.created_at)],
    ].forEach(([term, value]) => addDetail(term, value));
    reservationDialog.showModal();
  };

  const matchesReservationFilters = (reservation) => {
    const search = root.querySelector("[data-reservation-search]").value.trim().toLocaleLowerCase(locale);
    const status = root.querySelector("[data-reservation-status-filter]").value;
    const from = root.querySelector("[data-reservation-from]").value;
    const to = root.querySelector("[data-reservation-to]").value;
    const haystack = [reservation.reference, reservation.first_name, reservation.last_name, reservation.email, reservation.phone]
      .filter(Boolean)
      .join(" ")
      .toLocaleLowerCase(locale);
    return (!search || haystack.includes(search))
      && (!status || reservation.status === status)
      && (!from || reservation.check_out > from)
      && (!to || reservation.check_in <= to);
  };

  const renderReservations = () => {
    const filtered = reservations.filter(matchesReservationFilters);
    reservationRows.replaceChildren();
    reservationEmpty.hidden = filtered.length > 0;

    filtered.forEach((reservation) => {
      const row = document.createElement("tr");
      const cell = (value) => {
        const element = document.createElement("td");
        element.textContent = value == null || value === "" ? labels.empty : String(value);
        return element;
      };
      row.append(
        cell(reservation.reference),
        cell(`${reservation.first_name || ""} ${reservation.last_name || ""}`.trim()),
        cell(getRoomName(reservation.room_id)),
        cell(`${formatDate(reservation.check_in)} – ${formatDate(reservation.check_out)}`),
        cell(String(Math.max(0, Math.round((new Date(`${reservation.check_out}T00:00:00Z`) - new Date(`${reservation.check_in}T00:00:00Z`)) / 86400000)))),
        cell(`${reservation.adults || 0} ${labels.adults}, ${reservation.children || 0} ${labels.children}`),
        cell(formatMoney(reservation.total_xof))
      );

      const statusCell = document.createElement("td");
      const badge = document.createElement("span");
      badge.className = `admin-status-badge admin-status-badge--${reservation.status}`;
      badge.textContent = labels.statuses[reservation.status] || reservation.status;
      statusCell.append(badge);
      row.append(statusCell);

      const actions = document.createElement("td");
      actions.className = "admin-row-actions";
      const detailButton = document.createElement("button");
      detailButton.type = "button";
      detailButton.textContent = labels.details;
      detailButton.addEventListener("click", () => showReservationDetails(reservation));
      actions.append(detailButton);

      if (reservation.status === "confirmed") {
        const button = document.createElement("button");
        button.type = "button";
        button.textContent = labels.cancel;
        button.addEventListener("click", async () => {
          if (!window.confirm(labels.confirmCancel)) return;
          button.disabled = true;
          try {
            await window.MGH_DATA.cancelReservation(reservation.reference);
            await loadDashboard();
            announce(labels.saved);
          } catch (error) {
            console.error("Could not cancel reservation.", error);
            announce(labels.actionFailed, true);
          }
        });
        actions.append(button);
      }
      row.append(actions);
      reservationRows.append(row);
    });
  };

  const matchesTestimonialFilter = (testimonial) => {
    const status = root.querySelector("[data-testimonial-status-filter]").value;
    return !status || testimonial.status === status;
  };

  const renderRoomReviews = () => {
    const approvedByRoom = new Map();
    roomReviews.filter((review) => review.status === "approved").forEach((review) => {
      const aggregate = approvedByRoom.get(review.room_id) || { total: 0, count: 0 };
      aggregate.total += Number(review.rating) || 0;
      aggregate.count += 1;
      approvedByRoom.set(review.room_id, aggregate);
    });
    roomReviewSummaries.replaceChildren();
    Object.keys(window.MGH_CONFIG.rooms).forEach((roomId) => {
      const aggregate = approvedByRoom.get(roomId) || { total: 0, count: 0 };
      const card = document.createElement("article");
      card.className = "admin-card";
      const title = document.createElement("h3");
      title.textContent = getRoomName(roomId);
      const average = document.createElement("p");
      average.textContent = aggregate.count
        ? `⭐ ${(aggregate.total / aggregate.count).toLocaleString(locale, { maximumFractionDigits: 1 })}/5 (${aggregate.count} ${isEnglish ? "approved reviews" : "avis approuvés"})`
        : (isEnglish ? "No approved reviews yet" : "Aucun avis approuvé");
      card.append(title, average);
      roomReviewSummaries.append(card);
    });

    const filter = root.querySelector("[data-room-review-status-filter]").value;
    const filtered = roomReviews.filter((review) => !filter || review.status === filter);
    roomReviewList.replaceChildren();
    roomReviewEmpty.hidden = filtered.length > 0;
    if (filtered.length === 0) roomReviewEmpty.textContent = labels.noRoomReviews;

    filtered.forEach((review) => {
      const item = document.createElement("li");
      item.className = "testimonial-admin-card room-review-admin-card";
      const details = document.createElement("div");
      details.className = "testimonial-admin-card__details";
      const title = document.createElement("h3");
      title.textContent = `${Number(review.rating)}/5 · ${getRoomName(review.room_id)}`;
      const comment = document.createElement("p");
      comment.textContent = review.comment || "";
      const guest = document.createElement("p");
      guest.textContent = `${labels.reviewGuest}: ${review.guest_name || labels.empty} · ${review.guest_email || labels.empty}`;
      const booking = document.createElement("p");
      booking.textContent = `${labels.reviewBooking}: ${review.reservation_reference || labels.empty} · ${formatDate(review.check_in)} – ${formatDate(review.check_out)}`;
      const meta = document.createElement("p");
      meta.textContent = `${labels.statuses[review.status] || review.status} · ${formatDate(review.created_at)}`;
      details.append(title, comment, guest, booking, meta);

      const actions = document.createElement("div");
      actions.className = "testimonial-admin-card__actions";
      const addAction = (text, callback, danger = false) => {
        const button = document.createElement("button");
        button.type = "button";
        button.textContent = text;
        if (danger) button.className = "button--danger";
        button.addEventListener("click", callback);
        actions.append(button);
      };
      if (review.status !== "approved") {
        addAction(labels.approve, () => updateRoomReviewStatus(review.id, "approved"));
      }
      if (review.status !== "rejected") {
        addAction(labels.hide, () => updateRoomReviewStatus(review.id, "rejected"));
      }
      addAction(labels.edit, () => {
        roomReviewEditor.elements.id.value = review.id;
        roomReviewEditor.elements.rating.value = String(review.rating);
        roomReviewEditor.elements.comment.value = review.comment || "";
        roomReviewEditor.querySelector("[data-room-review-editor-title]").textContent = labels.roomReviewEditTitle;
        roomReviewEditor.hidden = false;
        roomReviewEditor.scrollIntoView({ behavior: "smooth", block: "center" });
      });
      addAction(labels.remove, async () => {
        if (!window.confirm(labels.roomReviewDeleteConfirm)) return;
        try {
          await window.MGH_DATA.deleteRoomReview(review.id);
          await loadDashboard();
          announce(labels.saved);
        } catch (error) {
          console.error("Could not delete room review.", error);
          announce(`${labels.actionFailed} ${error.message || ""}`.trim(), true);
        }
      }, true);
      item.append(details, actions);
      roomReviewList.append(item);
    });
  };

  const updateRoomReviewStatus = async (id, status) => {
    try {
      await window.MGH_DATA.setRoomReviewStatus(id, status);
      await loadDashboard();
      announce(labels.saved);
    } catch (error) {
      console.error("Could not moderate room review.", error);
      announce(`${labels.actionFailed} ${error.message || ""}`.trim(), true);
    }
  };

  const resetRoomReviewEditor = () => {
    roomReviewEditor.reset();
    roomReviewEditor.elements.id.value = "";
    roomReviewEditor.hidden = true;
  };

  const resetTestimonialEditor = () => {
    testimonialEditor.reset();
    testimonialEditor.elements.id.value = "";
    root.querySelector("[data-testimonial-editor-title]").textContent = labels.newTitle;
    root.querySelector("[data-testimonial-cancel-edit]").hidden = true;
  };

  const renderTestimonials = () => {
    const filtered = testimonials.filter(matchesTestimonialFilter);
    testimonialList.replaceChildren();
    testimonialEmpty.hidden = filtered.length > 0;

    filtered.forEach((testimonial) => {
      const item = document.createElement("li");
      item.className = "testimonial-admin-card";
      const details = document.createElement("div");
      details.className = "testimonial-admin-card__details";
      const title = document.createElement("h3");
      title.textContent = testimonial.author;
      const message = document.createElement("p");
      message.textContent = testimonial.message;
      const meta = document.createElement("p");
      meta.textContent = `${testimonial.rating}/5 · ${labels.statuses[testimonial.status] || testimonial.status} · ${formatDate(testimonial.created_at)}`;
      details.append(title, message, meta);

      const actions = document.createElement("div");
      actions.className = "testimonial-admin-card__actions";
      const addAction = (text, callback, danger = false) => {
        const button = document.createElement("button");
        button.type = "button";
        button.textContent = text;
        if (danger) button.className = "button--danger";
        button.addEventListener("click", callback);
        actions.append(button);
      };

      addAction(labels.edit, () => {
        testimonialEditor.elements.id.value = testimonial.id;
        testimonialEditor.elements.author.value = testimonial.author;
        testimonialEditor.elements.rating.value = String(testimonial.rating);
        testimonialEditor.elements.message.value = testimonial.message;
        root.querySelector("[data-testimonial-editor-title]").textContent = labels.editTitle;
        root.querySelector("[data-testimonial-cancel-edit]").hidden = false;
        testimonialEditor.scrollIntoView({ behavior: "smooth", block: "start" });
        testimonialEditor.elements.author.focus();
      });

      if (testimonial.status !== "approved") {
        addAction(labels.approve, () => updateTestimonialStatus(testimonial.id, "approved"));
      }
      if (testimonial.status !== "rejected") {
        addAction(labels.hide, () => updateTestimonialStatus(testimonial.id, "rejected"));
      }
      addAction(labels.remove, async () => {
        if (!window.confirm(labels.confirmDelete)) return;
        try {
          await window.MGH_DATA.deleteTestimonial(testimonial.id);
          await loadDashboard();
          announce(labels.saved);
        } catch (error) {
          console.error("Could not delete testimonial.", error);
          announce(labels.actionFailed, true);
        }
      }, true);
      item.append(details, actions);
      testimonialList.append(item);
    });
  };

  const updateTestimonialStatus = async (id, status) => {
    try {
      await window.MGH_DATA.setTestimonialStatus(id, status);
      await loadDashboard();
      announce(labels.saved);
    } catch (error) {
      console.error("Could not update testimonial status.", error);
      announce(labels.actionFailed, true);
    }
  };

  const renderRooms = () => {
    const list = root.querySelector("[data-admin-room-list]");
    const select = root.querySelector("[data-promotion-room]");
    list.replaceChildren();
    select.replaceChildren();
    select.add(new Option(isEnglish ? "All rooms" : "Toutes les chambres", ""));

    rooms.forEach((room) => {
      const name = isEnglish ? room.name_en : room.name_fr;
      select.add(new Option(name || room.id, room.id));

      const card = document.createElement("article");
      card.className = "admin-card";
      const title = document.createElement("h3");
      title.textContent = name || room.id;
      const price = document.createElement("label");
      const input = document.createElement("input");
      input.type = "number";
      input.min = "0";
      input.step = "1";
      input.value = String(room.price_xof ?? 0);
      price.append(document.createTextNode(isEnglish ? "Price (XOF)" : "Prix (XOF)"), input);
      const save = document.createElement("button");
      save.type = "button";
      save.textContent = isEnglish ? "Save price" : "Enregistrer le prix";
      save.addEventListener("click", async () => {
        const priceXof = Number(input.value);
        if (!Number.isSafeInteger(priceXof) || priceXof < 0) {
          announce(isEnglish ? "Enter a whole price of zero or more." : "Saisissez un prix entier supérieur ou égal à zéro.", true);
          input.focus();
          return;
        }
        save.disabled = true;
        try {
          const result = await window.MGH_DATA.setRoomPrice(room.id, priceXof);
          if (result?.room_id !== room.id || Number(result?.price_xof) !== priceXof) {
            throw new Error("Supabase did not confirm the saved room price.");
          }
          await loadDashboard();
          announce(labels.saved);
        } catch (error) {
          console.error("Could not update room price.", error);
          announce(`${labels.actionFailed} ${error.message || ""}`.trim(), true);
        } finally {
          save.disabled = false;
        }
      });
      card.append(title, price, save);
      list.append(card);
    });
  };

  const resetPromotionEditor = () => {
    const form = root.querySelector("[data-promotion-editor]");
    form.reset();
    form.elements.id.value = "";
    form.elements.active.checked = true;
  };

  const renderPromotions = () => {
    const list = root.querySelector("[data-admin-promotion-list]");
    list.replaceChildren();
    promotions.forEach((promotion) => {
      const card = document.createElement("article");
      card.className = "admin-card";
      const title = document.createElement("h3");
      title.textContent = promotion.name;
      const scope = promotion.room_id
        ? (rooms.find((room) => room.id === promotion.room_id)?.[isEnglish ? "name_en" : "name_fr"] || promotion.room_id)
        : (isEnglish ? "All rooms" : "Toutes les chambres");
      const details = document.createElement("p");
      details.textContent = `${scope} · ${promotion.discount_percent}% · ${formatDate(promotion.start_date)} – ${formatDate(promotion.end_date)} · ${promotion.active ? (isEnglish ? "Active" : "Active") : (isEnglish ? "Inactive" : "Inactive")}`;
      const toggleButton = document.createElement("button");
      toggleButton.type = "button";
      toggleButton.textContent = promotion.active
        ? (isEnglish ? "Deactivate" : "Désactiver")
        : (isEnglish ? "Activate" : "Activer");
      toggleButton.addEventListener("click", async () => {
        toggleButton.disabled = true;
        try {
          await window.MGH_DATA.savePromotion({
            id: promotion.id,
            roomId: promotion.room_id,
            name: promotion.name,
            discountPercent: promotion.discount_percent,
            startDate: promotion.start_date,
            endDate: promotion.end_date,
            active: !promotion.active,
          });
          await loadDashboard();
          announce(labels.saved);
        } catch (error) {
          console.error("Could not change promotion status.", error);
          announce(labels.actionFailed, true);
        }
      });
      const editButton = document.createElement("button");
      editButton.type = "button";
      editButton.textContent = labels.edit;
      editButton.addEventListener("click", () => {
        const form = root.querySelector("[data-promotion-editor]");
        form.elements.id.value = promotion.id;
        form.elements.name.value = promotion.name;
        form.elements.roomId.value = promotion.room_id || "";
        form.elements.discountPercent.value = promotion.discount_percent;
        form.elements.startDate.value = promotion.start_date;
        form.elements.endDate.value = promotion.end_date;
        form.elements.active.checked = promotion.active;
        form.scrollIntoView({ behavior: "smooth", block: "start" });
      });
      const deleteButton = document.createElement("button");
      deleteButton.type = "button";
      deleteButton.className = "button--danger";
      deleteButton.textContent = labels.remove;
      deleteButton.addEventListener("click", async () => {
        if (!window.confirm(isEnglish ? "Delete this promotion?" : "Supprimer cette promotion ?")) return;
        try {
          await window.MGH_DATA.deletePromotion(promotion.id);
          await loadDashboard();
          announce(labels.saved);
        } catch (error) {
          console.error("Could not delete promotion.", error);
          announce(labels.actionFailed, true);
        }
      });
      card.append(title, details, toggleButton, editButton, deleteButton);
      list.append(card);
    });
  };

  const renderOccupancy = () => {
    const list = root.querySelector("[data-admin-occupancy-list]");
    list.replaceChildren();
    occupiedPeriods.forEach((period) => {
      const card = document.createElement("article");
      card.className = "admin-card";
      const title = document.createElement("h3");
      title.textContent = getRoomName(period.roomId);
      const dates = document.createElement("p");
      dates.textContent = `${formatDate(period.checkIn)} – ${formatDate(period.checkOut)}`;
      card.append(title, dates);
      list.append(card);
    });
  };

  const loadDashboard = async () => {
    statusMessage.textContent = labels.loading;
    const requests = [
      ["reservations", window.MGH_DATA.getAdminReservations()],
      ["testimonials", window.MGH_DATA.getAdminTestimonials()],
      ["roomReviews", window.MGH_DATA.getAdminRoomReviews()],
      ["rooms", window.MGH_DATA.getAdminRooms()],
      ["promotions", window.MGH_DATA.getPromotions()],
      ["occupied", window.MGH_DATA.getOccupiedPeriods()],
      ["statistics", window.MGH_DATA.getReservationStatistics()],
    ];

    const results = await Promise.all(requests.map(([, promise]) => promise.catch((error) => ({ __error: error }))));
    requests.forEach(([name], index) => {
      const result = results[index];
      if (result?.__error) {
        console.error(`Could not load ${name}.`, result.__error);
        return;
      }
      if (name === "reservations") reservations = result;
      if (name === "testimonials") testimonials = result;
      if (name === "roomReviews") roomReviews = result;
      if (name === "rooms") rooms = result;
      if (name === "promotions") promotions = result;
      if (name === "occupied") occupiedPeriods = result;
      if (name === "statistics") statistics = result;
    });

    updateStatistics();
    renderReservations();
    renderTestimonials();
    renderRoomReviews();
    renderRooms();
    renderPromotions();
    renderOccupancy();

    const hasError = results.some((result) => result?.__error);
    if (hasError) announce(`${labels.loadFailed} ${results.filter((result) => result?.__error).map((result) => result.__error.message).filter(Boolean).join(" · ")}`, true);
    else statusMessage.textContent = "";
  };

  const showDashboard = async (user) => {
    if (verifyingUserId === user.id) return;
    verifyingUserId = user.id;
    adminUser = user;
    loginStatus.textContent = labels.loading;
    loginStatus.dataset.state = "loading";

    try {
      const isAdmin = await window.MGH_DATA.isBookingAdmin();
      if (!isAdmin) {
        await client.auth.signOut();
        adminUser = null;
        dashboard.hidden = true;
        loginSection.hidden = false;
        loginStatus.textContent = labels.notAdmin;
        loginStatus.dataset.state = "error";
        return;
      }
      loginSection.hidden = true;
      dashboard.hidden = false;
      root.querySelector("[data-admin-identity]").textContent = user.email || "";
      await loadDashboard();
    } catch (error) {
      console.error("Could not verify administrator authorization.", error);
      await client.auth.signOut();
      adminUser = null;
      dashboard.hidden = true;
      loginSection.hidden = false;
      loginStatus.textContent = labels.verificationFailed;
      loginStatus.dataset.state = "error";
    } finally {
      verifyingUserId = null;
    }
  };

  loginForm.addEventListener("submit", async (event) => {
    event.preventDefault();
    const button = loginForm.querySelector("[type='submit']");
    button.disabled = true;
    button.setAttribute("aria-busy", "true");
    loginStatus.textContent = labels.loading;
    loginStatus.dataset.state = "loading";
    try {
      const { data, error } = await client.auth.signInWithPassword({
        email: loginForm.elements.email.value.trim(),
        password: loginForm.elements.password.value,
      });
      if (error) throw error;
      await showDashboard(data.user);
    } catch (error) {
      console.error("Administrator sign-in failed.", error);
      loginStatus.textContent = labels.loginFailed;
      loginStatus.dataset.state = "error";
    } finally {
      button.disabled = false;
      button.removeAttribute("aria-busy");
    }
  });

  root.querySelector("[data-admin-signout]").addEventListener("click", async () => {
    await client.auth.signOut();
    dashboard.hidden = true;
    loginSection.hidden = false;
    loginForm.reset();
    loginStatus.textContent = labels.authRequired;
  });

  client.auth.onAuthStateChange((_event, session) => {
    if (session?.user && !adminUser) {
      window.setTimeout(() => showDashboard(session.user), 0);
    } else if (!session) {
      adminUser = null;
      dashboard.hidden = true;
      loginSection.hidden = false;
    }
  });

  root.querySelectorAll("[data-admin-view]").forEach((button) => {
    button.addEventListener("click", () => {
      const view = button.dataset.adminView;
      ["reservations", "rooms", "promotions", "occupancy", "testimonials"].forEach((name) => {
        root.querySelector(`[data-admin-${name}]`).hidden = name !== view;
      });
      root.querySelectorAll("[data-admin-view]").forEach((tab) => {
        tab.setAttribute("aria-pressed", String(tab === button));
      });
    });
  });

  const promotionEditor = root.querySelector("[data-promotion-editor]");
  root.querySelector("[data-promotion-reset]").addEventListener("click", resetPromotionEditor);
  promotionEditor.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (!promotionEditor.reportValidity()) return;
    const values = new FormData(promotionEditor);
    if (values.get("endDate") < values.get("startDate")) {
      announce(isEnglish ? "End date must not precede start date." : "La date de fin ne peut précéder la date de début.", true);
      return;
    }
    try {
      await window.MGH_DATA.savePromotion({
        id: values.get("id") || null,
        roomId: values.get("roomId") || null,
        name: values.get("name").toString(),
        discountPercent: values.get("discountPercent"),
        startDate: values.get("startDate"),
        endDate: values.get("endDate"),
        active: values.get("active") === "on",
      });
      resetPromotionEditor();
      await loadDashboard();
      announce(labels.saved);
    } catch (error) {
      console.error("Could not save promotion.", error);
      announce(labels.actionFailed, true);
    }
  });

  [
    "[data-reservation-search]",
    "[data-reservation-status-filter]",
    "[data-reservation-from]",
    "[data-reservation-to]",
  ].forEach((selector) => root.querySelector(selector).addEventListener("input", renderReservations));
  root.querySelector("[data-testimonial-status-filter]").addEventListener("change", renderTestimonials);
  root.querySelector("[data-room-review-status-filter]").addEventListener("change", renderRoomReviews);
  root.querySelector("[data-admin-refresh]").addEventListener("click", loadDashboard);
  root.querySelector("[data-testimonial-cancel-edit]").addEventListener("click", resetTestimonialEditor);
  root.querySelector("[data-room-review-cancel]").addEventListener("click", resetRoomReviewEditor);

  roomReviewEditor.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (!roomReviewEditor.reportValidity()) return;
    const values = new FormData(roomReviewEditor);
    try {
      await window.MGH_DATA.updateRoomReview(
        values.get("id"),
        Number(values.get("rating")),
        values.get("comment").toString()
      );
      resetRoomReviewEditor();
      await loadDashboard();
      announce(labels.saved);
    } catch (error) {
      console.error("Could not edit room review.", error);
      announce(`${labels.actionFailed} ${error.message || ""}`.trim(), true);
    }
  });

  testimonialEditor.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (!testimonialEditor.reportValidity()) return;
    const values = new FormData(testimonialEditor);
    const testimonial = {
      id: values.get("id") || null,
      author: values.get("author").toString(),
      rating: Number(values.get("rating")),
      message: values.get("message").toString(),
    };
    try {
      await window.MGH_DATA.saveAdminTestimonial(testimonial);
      resetTestimonialEditor();
      await loadDashboard();
      announce(labels.saved);
    } catch (error) {
      console.error("Could not save testimonial.", error);
      announce(labels.actionFailed, true);
    }
  });

  client.auth.getSession().then(({ data, error }) => {
    if (error) {
      console.error("Could not restore administrator session.", error);
      loginStatus.textContent = labels.authRequired;
      return;
    }
    if (data.session?.user) showDashboard(data.session.user);
    else loginStatus.textContent = labels.authRequired;
  });
})();
