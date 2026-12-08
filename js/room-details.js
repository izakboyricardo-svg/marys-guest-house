(() => {
  const config = window.MGH_CONFIG;
  const page = document.querySelector("[data-room-details]");
  if (!config || !page) return;

  const isFrench = document.documentElement.lang.toLowerCase().startsWith("fr");
  const locale = isFrench ? "fr-FR" : "en-GB";
  const query = new URLSearchParams(location.search);
  const staticRoomId = page.dataset.roomId;
  const roomId = staticRoomId || query.get("room");
  const room = roomId && Object.hasOwn(config.rooms, roomId)
    ? config.rooms[roomId]
    : null;
  const labels = isFrench
    ? {
        missing: "Cette chambre n’a pas été trouvée.",
        rooms: "Voir toutes les chambres",
        capacity: "Capacité",
        capacityUnknown: "À confirmer auprès de l’établissement",
        nightly: "nuit",
        promotionNotice: (percent) => `Une promotion de ${percent}% est actuellement applicable aux dates choisies. Le montant définitif sera calculé et confirmé par le serveur lors de la réservation.`,
        promotionBadge: (percent) => `-${percent} % PROMOTION`,
        regularTotal: "Tarif normal pour le séjour",
        promotionTotal: "Prix promotionnel pour le séjour",
        availabilityChecking: "Vérification de la disponibilité…",
        availabilityAvailable: "Disponible pour les dates choisies.",
        availabilityOccupied: "Occupée pour les dates choisies.",
        availabilityUnavailable: "Cette chambre n’est pas disponible pour ces dates.",
        availabilityError: "La disponibilité n’a pas pu être vérifiée. Réessayez.",
        from: "À partir de",
        amenities: "Équipements et services",
        overview: "Aperçu de la chambre",
        reviewsTitle: "Avis vérifiés sur cette chambre",
        reviewsLoading: "Chargement des avis approuvés…",
        reviewsUnavailable: "Les avis ne sont pas disponibles pour le moment.",
        noReviews: "Aucun avis approuvé pour cette chambre.",
        reviewAverage: (average, count) => `⭐ ${average.toLocaleString(locale, { maximumFractionDigits: 1 })}/5 (${count} avis)`,
        reviewReference: "Référence de réservation",
        reviewEmail: "E-mail utilisé lors de la réservation",
        reviewRating: "Votre note",
        reviewComment: "Votre commentaire",
        reviewSubmit: "Envoyer l’avis pour validation",
        reviewPending: "Merci. Votre avis est enregistré et attend la validation de l’établissement.",
        reviewInvalidStay: "Nous n’avons pas pu vérifier un séjour terminé avec cette référence et cet e-mail.",
        reviewDuplicate: "Un avis a déjà été soumis pour cette réservation.",
        reviewFailed: "L’avis n’a pas pu être envoyé. Vérifiez les informations et réessayez.",
        reviewRatings: ["5 étoiles", "4 étoiles", "3 étoiles", "2 étoiles", "1 étoile"],
        gallery: "Photos des espaces d’hébergement",
        galleryNote: "Les photos disponibles ne sont pas toutes identifiées chambre par chambre.",
        occupiedTitle: "Périodes déjà réservées",
        occupiedEmpty: "Aucune réservation prévue pour le moment.",
        occupiedLoading: "Chargement des périodes réservées…",
        occupiedError: "Les périodes réservées ne peuvent pas être chargées pour le moment.",
        occupiedRange: (checkIn, checkOut) => `Occupée du ${checkIn} au ${checkOut}.`,
        arrival: "Date d’arrivée",
        departure: "Date de départ",
        reserve: "Réserver cette chambre",
        close: "Fermer la photo",
        previous: "Photo précédente",
        next: "Photo suivante",
        photo: "Photo",
        invalidDates: "La date de départ doit être postérieure à la date d’arrivée.",
      }
    : {
        missing: "This room could not be found.",
        rooms: "View all rooms",
        capacity: "Capacity",
        capacityUnknown: "Please confirm with the property",
        nightly: "night",
        promotionNotice: (percent) => `A ${percent}% promotion is currently applicable to the selected dates. The final amount will be calculated and confirmed by the server when you book.`,
        promotionBadge: (percent) => `-${percent}% PROMOTION`,
        regularTotal: "Regular stay total",
        promotionTotal: "Promotional stay total",
        availabilityChecking: "Checking availability…",
        availabilityAvailable: "Available for the selected dates.",
        availabilityOccupied: "Occupied for the selected dates.",
        availabilityUnavailable: "This room is unavailable for those dates.",
        availabilityError: "Availability could not be checked. Please try again.",
        from: "From",
        amenities: "Amenities and services",
        overview: "Room overview",
        reviewsTitle: "Verified reviews for this room",
        reviewsLoading: "Loading approved reviews…",
        reviewsUnavailable: "Reviews are unavailable right now.",
        noReviews: "There are no approved reviews for this room yet.",
        reviewAverage: (average, count) => `⭐ ${average.toLocaleString(locale, { maximumFractionDigits: 1 })}/5 (${count} reviews)`,
        reviewReference: "Reservation reference",
        reviewEmail: "Email used for the reservation",
        reviewRating: "Your rating",
        reviewComment: "Your comment",
        reviewSubmit: "Submit review for moderation",
        reviewPending: "Thank you. Your review was saved and is awaiting approval.",
        reviewInvalidStay: "We could not verify a completed stay with that reference and email.",
        reviewDuplicate: "A review has already been submitted for this reservation.",
        reviewFailed: "The review could not be submitted. Check the details and try again.",
        reviewRatings: ["5 stars", "4 stars", "3 stars", "2 stars", "1 star"],
        gallery: "Guest accommodation photos",
        galleryNote: "The available photos are not all identified room by room.",
        occupiedTitle: "Already booked dates",
        occupiedEmpty: "No bookings scheduled at the moment.",
        occupiedLoading: "Loading booked dates…",
        occupiedError: "Booked dates could not be loaded right now.",
        occupiedRange: (checkIn, checkOut) => `Occupied from ${checkIn} to ${checkOut}.`,
        arrival: "Check-in date",
        departure: "Check-out date",
        reserve: "Book This Room",
        close: "Close photo",
        previous: "Previous photo",
        next: "Next photo",
        photo: "Photo",
        invalidDates: "Check-out must be later than check-in.",
      };
  const text = (selector, value) => {
    const element = page.querySelector(selector);
    if (element) element.textContent = value;
  };
  const setMetaContent = (selector, value) => {
    const element = document.querySelector(selector);
    if (element) element.content = value;
  };
  const roomsPath = isFrench ? "chambres.html" : "rooms.html";
  if (!staticRoomId && query.has("room")) {
    if (room) {
      const roomNumber = roomId.replace(/^room-/, "");
      const target = new URL(
        isFrench ? `/chambre-${roomNumber}.html` : `/en/room-${roomNumber}.html`,
        location.origin
      );
      ["arrivalDate", "departureDate"].forEach((key) => {
        const value = query.get(key);
        if (value) target.searchParams.set(key, value);
      });
      location.replace(target.href);
    } else {
      location.replace(
        new URL(
          isFrench ? "/__invalid-room__.html" : "/en/__invalid-room__.html",
          location.origin
        ).href
      );
    }
    return;
  }
  if (!room) {
    const robotsMeta = document.querySelector('meta[name="robots"]');
    if (robotsMeta) robotsMeta.content = "noindex, follow";
    text("[data-room-error]", labels.missing);
    const roomLayout = page.querySelector(".room-detail-layout");
    if (roomLayout) roomLayout.hidden = true;
    const link = page.querySelector("[data-rooms-link]");
    if (link) {
      link.href = roomsPath;
      link.textContent = labels.rooms;
    }
    return;
  }

  const name = isFrench ? room.nameFr : room.nameEn;
  const roomDetail = config.roomDetailDescriptions[roomId];
  const roomDescription = roomDetail
    ? roomDetail[isFrench ? "fr" : "en"]
    : isFrench
      ? room.descriptionFr
      : room.descriptionEn;
  const title = document.title;
  const canonicalUrl = new URL(location.pathname, "https://maryguesthouse.com");
  const canonicalHref = canonicalUrl.href;
  const descriptionMeta = document.querySelector('meta[name="description"]');
  const seoDescription = descriptionMeta
    ? descriptionMeta.content
    : roomDescription;
  const imageBase = isFrench ? "assets/images/" : "../assets/images/";
  const shareImageUrl = new URL(`${imageBase}${room.image}`, canonicalUrl).href;
  const openGraphImage = document.querySelector('meta[property="og:image"]');
  if (openGraphImage) openGraphImage.content = shareImageUrl;
  setMetaContent('meta[name="twitter:image"]', shareImageUrl);
  const openGraphImageAlt = document.querySelector('meta[property="og:image:alt"]');
  if (openGraphImageAlt) openGraphImageAlt.content = isFrench ? room.imageAltFr : room.imageAltEn;
  const amenityNames = isFrench
    ? { wifi: "Wi-Fi", hotWater: "Eau chaude", airConditioning: "Climatisation", television: "Télévision" }
    : { wifi: "Wi-Fi", hotWater: "Hot water", airConditioning: "Air conditioning", television: "Television" };
  const webPageId = `${canonicalHref}#webpage`;
  const roomSchemaId = `${canonicalHref}#room`;
  const schema = {
    "@context": "https://schema.org",
    "@graph": [
      {
        "@type": "WebPage",
        "@id": webPageId,
        url: canonicalHref,
        name: title,
        description: seoDescription,
        inLanguage: isFrench ? "fr-TG" : "en-TG",
        isPartOf: { "@id": "https://maryguesthouse.com/#website" },
        mainEntity: { "@id": roomSchemaId },
        breadcrumb: { "@id": `${canonicalHref}#breadcrumb` },
      },
      {
        "@type": "HotelRoom",
        "@id": roomSchemaId,
        url: canonicalHref,
        name,
        description: roomDescription,
        occupancy: { "@type": "QuantitativeValue", maxValue: room.capacity },
        amenityFeature: room.amenities.map((amenity) => ({
          "@type": "LocationFeatureSpecification",
          name: amenityNames[amenity],
          value: true,
        })),
        containedInPlace: {
          "@id": "https://maryguesthouse.com/#marys-guest-house",
        },
      },
      {
        "@type": "BreadcrumbList",
        "@id": `${canonicalHref}#breadcrumb`,
        itemListElement: [
          {
            "@type": "ListItem",
            position: 1,
            name: isFrench ? "Accueil" : "Home",
            item: isFrench ? "https://maryguesthouse.com/" : "https://maryguesthouse.com/en/",
          },
          {
            "@type": "ListItem",
            position: 2,
            name: isFrench ? "Chambres" : "Rooms",
            item: isFrench ? "https://maryguesthouse.com/chambres.html" : "https://maryguesthouse.com/en/rooms.html",
          },
          {
            "@type": "ListItem",
            position: 3,
            name,
            item: canonicalHref,
          },
        ],
      },
    ],
  };
  let structuredData = document.querySelector("#room-structured-data");
  if (!structuredData) {
    structuredData = document.createElement("script");
    structuredData.id = "room-structured-data";
    structuredData.type = "application/ld+json";
    document.head.append(structuredData);
  }
  structuredData.textContent = JSON.stringify(schema);
  const xofRate = config.currency.xofPerCurrency;
  const currencyKey = "mghPreferredCurrency";
  let currency = config.currency.default;
  try {
    const saved = localStorage.getItem(currencyKey);
    if (Object.hasOwn(xofRate, saved)) currency = saved;
  } catch (error) {
    console.warn("Could not read the preferred currency from local storage.", error);
  }
  const formatMoney = (value) => {
    const amount = value / xofRate[currency];
    return currency === "XOF"
      ? `${new Intl.NumberFormat(locale, { maximumFractionDigits: 0 }).format(amount)} FCFA`
      : new Intl.NumberFormat(locale, { style: "currency", currency, maximumFractionDigits: 2 }).format(amount);
  };
  const pricing = config.pricing[room.pricingKey];
  const rateElement = page.querySelector("[data-room-rate]");
  const promotionNotice = document.createElement("p");
  promotionNotice.className = "room-promotion-note";
  promotionNotice.hidden = true;
  promotionNotice.setAttribute("role", "status");
  promotionNotice.setAttribute("aria-live", "polite");
  rateElement.after(promotionNotice);
  let promotionRequest = 0;
  const refreshPromotion = async () => {
    const requestId = ++promotionRequest;
    promotionNotice.hidden = true;
    promotionNotice.replaceChildren();
    if (arrival.value < todayString || departure.value <= arrival.value) return;
    try {
      const quote = await window.MGH_DATA.getRoomPromotionQuote(
        roomId, arrival.value, departure.value
      );
      if (requestId !== promotionRequest) return;
      if (quote?.promotionPercent > 0) {
        const badge = document.createElement("span");
        badge.className = "room-promotion-note__badge";
        badge.textContent = labels.promotionBadge(quote.promotionPercent);
        const regular = document.createElement("span");
        regular.textContent = `${labels.regularTotal} : `;
        const oldPrice = document.createElement("del");
        oldPrice.textContent = formatMoney(quote.normalTotalXof);
        const reduced = document.createElement("strong");
        reduced.textContent = `${labels.promotionTotal} : ${formatMoney(quote.totalXof)} (${quote.nights} ${isFrench ? "nuit(s)" : "night(s)"})`;
        promotionNotice.append(badge, regular, oldPrice, reduced);
        promotionNotice.hidden = false;
      }
    } catch (error) {
      if (requestId !== promotionRequest) return;
      console.warn("Could not check the room promotion.", error);
    }
  };

  text("[data-room-title]", name);
  text("[data-room-overview-title]", labels.overview);
  text("[data-room-description]", roomDescription);
  text("[data-room-capacity-label]", labels.capacity);
  text("[data-room-capacity]", room.capacity ? String(room.capacity) : labels.capacityUnknown);
  const occupiedDateFormatter = new Intl.DateTimeFormat(locale, {
    day: "numeric",
    month: "long",
    timeZone: "UTC",
  });
  const occupiedSection = document.createElement("section");
  occupiedSection.className = "room-occupied-periods";
  occupiedSection.setAttribute("aria-labelledby", "room-occupied-heading");
  const occupiedHeading = document.createElement("h2");
  occupiedHeading.id = "room-occupied-heading";
  occupiedHeading.textContent = labels.occupiedTitle;
  const occupiedContent = document.createElement("div");
  occupiedContent.setAttribute("role", "status");
  occupiedContent.setAttribute("aria-live", "polite");
  occupiedContent.textContent = labels.occupiedLoading;
  occupiedSection.append(occupiedHeading, occupiedContent);
  const renderRate = () => {
    text("[data-room-rate]", `${pricing.rateType === "from" ? `${labels.from} ` : ""}${formatMoney(pricing.nightlyRate)} / ${labels.nightly}`);
    const note = page.querySelector("[data-room-currency-note]");
    if (note) {
      note.hidden = currency === "XOF";
      note.textContent = isFrench
        ? `Montant indicatif, facturation en FCFA. Taux de référence : ${config.currency.updatedOn}.`
        : `Indicative amount; billing is in XOF. Reference rates: ${config.currency.updatedOn}.`;
    }
  };
  renderRate();
  window.MGH_DATA.getPublicRoomPrice(roomId)
    .then((priceXof) => {
      pricing.nightlyRate = priceXof;
      renderRate();
    })
    .catch((error) => {
      console.error("Could not load the current room price.", error);
    });
  document.addEventListener("mgh-currency-change", (event) => {
    currency = event.detail.currency;
    renderRate();
  });
  const mainImage = page.querySelector("[data-room-main-image]");
  mainImage.src = `${imageBase}${room.image}`;
  const roomImageWidths = {
    "chambre-lit-bleu-01.jpg": 1536,
    "chambre-lit-bleu-02.jpg": 809,
    "chambre-lit-rayures-bleues-01.jpg": 780,
    "chambre-lit-bureau-01.jpg": 1536,
    "chambre-lit-bureau-02.jpg": 1600,
    "chambre-lit-bureau-04.jpg": 1536,
    "chambre-lit-bureau-05.jpg": 809,
    "chambre-lit-bureau-06.jpg": 1536,
    "restaurant-salade-composee-02.jpg": 1448,
    "restaurant-salade-legumes-02.jpg": 1536,
    "restaurant-salade-avocat-01.jpg": 1600,
    "restaurant-salade-avocat-02.jpg": 1600,
    "facade-guest-house-01.jpg": 1536,
    "chambre-lit-fauteuil-03.jpg": 1600,
    "chambre-lit-raye-01.jpg": 1448,
    "chambre-lit-raye-02.jpg": 1536,
    "chambre-lit-fauteuil-01.jpg": 1600,
    "chambre-lit-fauteuil-02.jpg": 1536,
    "chambre-lit-bureau-03.jpg": 1448,
    "chambre-lit-tv-02.jpg": 540,
    "chambre-lit-vert-01.jpg": 1448,
  };
  const roomImageSrcset = (image) => {
    const width = roomImageWidths[image];
    if (!width) return "";
    const base = image.replace(/\.jpe?g$/i, "");
    const candidates = [];
    if (width > 480) candidates.push(`${imageBase}${base}-480.webp 480w`);
    if (width > 960) candidates.push(`${imageBase}${base}-960.webp 960w`);
    candidates.push(`${imageBase}${base}.webp ${width}w`);
    return candidates.join(", ");
  };
  const mainSrcset = roomImageSrcset(room.image);
  if (mainSrcset) {
    mainImage.srcset = mainSrcset;
    mainImage.sizes = "(max-width: 640px) 92vw, (max-width: 1000px) 70vw, 900px";
  }
  mainImage.alt = isFrench ? room.imageAltFr : room.imageAltEn;
  text("[data-room-amenities-title]", labels.amenities);
  text("[data-room-gallery-title]", labels.gallery);
  text("[data-room-gallery-note]", labels.galleryNote);

  const equipmentLabels = amenityNames;
  const equipmentIcons = {
    wifi: '<path d="M2 8.8a15 15 0 0 1 20 0M5.5 12.3a10 10 0 0 1 13 0M9 15.8a5 5 0 0 1 6 0M12 19h.01"/>',
    hotWater: '<path d="M7 3c0 2-2 2-2 4s2 2 2 4m5-8c0 2-2 2-2 4s2 2 2 4m5-8c0 2-2 2-2 4s2 2 2 4M4 14h16v7H4z"/>',
    airConditioning: '<path d="M12 2v20M4.93 4.93l14.14 14.14M2 12h20M4.93 19.07 19.07 4.93"/>',
    television: '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="m8 2 4 3 4-3m-8 17v3m8-3v3"/>',
  };
  const amenities = page.querySelector("[data-room-amenities]");
  room.amenities.forEach((amenity) => {
    const item = document.createElement("li");
    const icon = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    icon.setAttribute("viewBox", "0 0 24 24");
    icon.setAttribute("aria-hidden", "true");
    icon.innerHTML = equipmentIcons[amenity];
    const label = document.createElement("span");
    label.textContent = equipmentLabels[amenity];
    item.append(icon, label);
    amenities.append(item);
  });

  const reviewsSection = document.createElement("section");
  reviewsSection.className = "room-reviews";
  reviewsSection.setAttribute("aria-labelledby", "room-reviews-heading");
  const reviewsHeading = document.createElement("h2");
  reviewsHeading.id = "room-reviews-heading";
  reviewsHeading.textContent = labels.reviewsTitle;
  const reviewsSummary = document.createElement("p");
  reviewsSummary.className = "room-reviews__summary";
  reviewsSummary.setAttribute("role", "status");
  reviewsSummary.setAttribute("aria-live", "polite");
  reviewsSummary.textContent = labels.reviewsLoading;
  const reviewsList = document.createElement("ul");
  reviewsList.className = "room-reviews__list";
  const reviewForm = document.createElement("form");
  reviewForm.className = "room-review-form";
  const reviewFormHeading = document.createElement("h3");
  reviewFormHeading.textContent = isFrench
    ? "Vous avez séjourné dans cette chambre ?"
    : "Have you stayed in this room?";
  const referenceLabel = document.createElement("label");
  referenceLabel.textContent = labels.reviewReference;
  const referenceInput = document.createElement("input");
  referenceInput.name = "reservationReference";
  referenceInput.type = "text";
  referenceInput.autocomplete = "off";
  referenceInput.maxLength = 100;
  referenceInput.required = true;
  referenceLabel.append(referenceInput);
  const emailLabel = document.createElement("label");
  emailLabel.textContent = labels.reviewEmail;
  const emailInput = document.createElement("input");
  emailInput.name = "email";
  emailInput.type = "email";
  emailInput.autocomplete = "email";
  emailInput.maxLength = 254;
  emailInput.required = true;
  emailLabel.append(emailInput);
  const ratingLabel = document.createElement("label");
  ratingLabel.textContent = labels.reviewRating;
  const ratingSelect = document.createElement("select");
  ratingSelect.name = "rating";
  ratingSelect.required = true;
  labels.reviewRatings.forEach((label, index) => {
    ratingSelect.add(new Option(`★ ${label}`, String(5 - index)));
  });
  ratingLabel.append(ratingSelect);
  const commentLabel = document.createElement("label");
  commentLabel.textContent = labels.reviewComment;
  const commentInput = document.createElement("textarea");
  commentInput.name = "comment";
  commentInput.minLength = 15;
  commentInput.maxLength = 2000;
  commentInput.rows = 4;
  commentInput.required = true;
  commentLabel.append(commentInput);
  const reviewSubmit = document.createElement("button");
  reviewSubmit.type = "submit";
  reviewSubmit.textContent = labels.reviewSubmit;
  const reviewStatus = document.createElement("p");
  reviewStatus.className = "room-reviews__status";
  reviewStatus.setAttribute("role", "status");
  reviewStatus.setAttribute("aria-live", "polite");
  reviewForm.append(reviewFormHeading, referenceLabel, emailLabel, ratingLabel, commentLabel, reviewSubmit, reviewStatus);
  reviewsSection.append(reviewsHeading, reviewsSummary, reviewsList, reviewForm);
  page.querySelector(".room-detail").append(reviewsSection);

  const loadRoomReviews = async () => {
    try {
      const result = await window.MGH_DATA.getPublicRoomReviews(roomId);
      reviewsSummary.textContent = labels.reviewAverage(result.averageRating, result.reviewCount);
      reviewsList.replaceChildren();
      if (result.reviews.length === 0) {
        const empty = document.createElement("li");
        empty.textContent = labels.noReviews;
        reviewsList.append(empty);
        return;
      }
      result.reviews.forEach((review) => {
        const item = document.createElement("li");
        item.className = "room-review-card";
        const rating = document.createElement("p");
        const numericRating = Number(review.rating);
        if (!Number.isInteger(numericRating) || numericRating < 1 || numericRating > 5) return;
        rating.textContent = `${"★".repeat(numericRating)}${"☆".repeat(5 - numericRating)} (${numericRating}/5)`;
        const comment = document.createElement("blockquote");
        comment.textContent = String(review.comment || "");
        item.append(rating, comment);
        reviewsList.append(item);
      });
    } catch (error) {
      console.warn("Could not load approved room reviews.", error);
      reviewsSummary.textContent = labels.reviewsUnavailable;
    }
  };
  loadRoomReviews();
  reviewForm.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (!reviewForm.reportValidity()) return;
    reviewSubmit.disabled = true;
    reviewSubmit.setAttribute("aria-busy", "true");
    reviewStatus.textContent = "";
    try {
      await window.MGH_DATA.submitRoomReview({
        roomId,
        reservationReference: referenceInput.value,
        email: emailInput.value,
        rating: ratingSelect.value,
        comment: commentInput.value,
      });
      reviewForm.reset();
      reviewStatus.textContent = labels.reviewPending;
      reviewStatus.dataset.state = "success";
    } catch (error) {
      console.error("Could not submit a room review.", error);
      const message = error?.message || "";
      reviewStatus.textContent = /already submitted/i.test(message)
        ? labels.reviewDuplicate
        : /completed stay|could not be verified/i.test(message)
          ? labels.reviewInvalidStay
          : labels.reviewFailed;
      reviewStatus.dataset.state = "error";
    } finally {
      reviewSubmit.disabled = false;
      reviewSubmit.removeAttribute("aria-busy");
    }
  });

  const searchForm = page.querySelector("[data-room-date-form]");
  page.querySelector(".room-detail__booking").insertBefore(
    occupiedSection,
    searchForm
  );
  window.MGH_DATA.getOccupiedPeriods()
    .then((periods) => {
      const roomPeriods = periods.filter((period) => period.roomId === roomId);
      occupiedContent.replaceChildren();

      if (roomPeriods.length === 0) {
        occupiedContent.textContent = labels.occupiedEmpty;
        return;
      }

      const list = document.createElement("ul");
      roomPeriods.forEach((period) => {
        const checkIn = occupiedDateFormatter.format(
          new Date(`${period.checkIn}T00:00:00Z`)
        );
        const checkOut = occupiedDateFormatter.format(
          new Date(`${period.checkOut}T00:00:00Z`)
        );
        const item = document.createElement("li");
        item.textContent = labels.occupiedRange(checkIn, checkOut);
        list.append(item);
      });
      occupiedContent.append(list);
    })
    .catch((error) => {
      console.error("Could not load occupied room periods.", error);
      occupiedContent.textContent = labels.occupiedError;
    });

  const arrival = searchForm.elements.arrivalDate;
  const departure = searchForm.elements.departureDate;
  const availabilityMessage = document.createElement("p");
  availabilityMessage.className = "form-status";
  availabilityMessage.setAttribute("role", "status");
  availabilityMessage.setAttribute("aria-live", "polite");
  searchForm.after(availabilityMessage);
  const today = new Date();
  const todayString = [today.getFullYear(), String(today.getMonth() + 1).padStart(2, "0"), String(today.getDate()).padStart(2, "0")].join("-");
  arrival.min = todayString;
  arrival.value = query.get("arrivalDate") || "";
  departure.value = query.get("departureDate") || "";
  departure.min = arrival.value || arrival.min;
  const reserve = page.querySelector("[data-room-reserve]");
  const bookingBar = document.createElement("div");
  bookingBar.className = "room-booking-bar";
  bookingBar.setAttribute("aria-label", isFrench ? "Accès rapide à la réservation" : "Quick booking access");
  const bookingBarLink = document.createElement("a");
  bookingBarLink.textContent = labels.reserve;
  bookingBar.append(bookingBarLink);
  page.append(bookingBar);
  let availabilityState = null;
  let availabilityRequest = 0;
  const setReservationLinksDisabled = (disabled) => {
    [reserve, bookingBarLink].forEach((link) => {
      link.setAttribute("aria-disabled", String(disabled));
      if (disabled) link.setAttribute("tabindex", "-1");
      else link.removeAttribute("tabindex");
    });
  };
  [reserve, bookingBarLink].forEach((link) => {
    link.addEventListener("click", (event) => {
      if (link.getAttribute("aria-disabled") === "true") {
        event.preventDefault();
      }
    });
  });
  const updateBookingLink = () => {
    departure.min = arrival.value || arrival.min;
    const languageLink = document.querySelector("header > a[lang]");
    if (languageLink) {
      const target = new URL(languageLink.href);
      target.searchParams.delete("room");
      if (arrival.value) target.searchParams.set("arrivalDate", arrival.value);
      else target.searchParams.delete("arrivalDate");
      if (departure.value) target.searchParams.set("departureDate", departure.value);
      else target.searchParams.delete("departureDate");
      languageLink.href = target.href;
    }
    const url = new URL(isFrench ? "reservation.html" : "booking.html", location.href);
    url.searchParams.set("room", roomId);
    if (arrival.value >= todayString && departure.value > arrival.value) {
      url.searchParams.set("arrivalDate", arrival.value);
      url.searchParams.set("departureDate", departure.value);
      reserve.href = url.href;
      bookingBarLink.href = url.href;
      setReservationLinksDisabled(availabilityState !== "available");
    } else {
      reserve.href = `${url.pathname}?room=${encodeURIComponent(roomId)}`;
      bookingBarLink.href = reserve.href;
      if (arrival.value || departure.value) {
        setReservationLinksDisabled(true);
      } else {
        setReservationLinksDisabled(false);
      }
    }
  };
  const checkAvailability = async () => {
    const requestId = ++availabilityRequest;
    const validStay =
      arrival.value >= todayString &&
      departure.value > arrival.value;

    if (!validStay) {
      availabilityState = null;
      availabilityMessage.textContent = "";
      refreshPromotion();
      updateBookingLink();
      return;
    }

    availabilityState = "checking";
    availabilityMessage.textContent = labels.availabilityChecking;
    updateBookingLink();
    refreshPromotion();

    try {
      const result = await window.MGH_DATA.getAvailability(
        roomId,
        arrival.value,
        departure.value
      );

      if (requestId !== availabilityRequest) return;

      availabilityState = result.status;
      availabilityMessage.textContent =
        labels[
          result.status === "available"
            ? "availabilityAvailable"
            : result.status === "occupied"
              ? "availabilityOccupied"
              : "availabilityUnavailable"
        ];

      if (Number.isInteger(result.nightlyRateXof) && result.nightlyRateXof >= 0) {
        pricing.nightlyRate = result.nightlyRateXof;
      }
      renderRate();
      if (Number.isInteger(result.capacity) && result.capacity > 0) {
        room.capacity = result.capacity;
        text("[data-room-capacity]", String(result.capacity));
      }

      updateBookingLink();
    } catch (error) {
      if (requestId !== availabilityRequest) return;

      console.error("Could not verify room availability.", error);
      availabilityState = "error";
      availabilityMessage.textContent = labels.availabilityError;
      updateBookingLink();
    }
  };
  text("[data-date-arrival-label]", labels.arrival);
  text("[data-date-departure-label]", labels.departure);
  reserve.textContent = labels.reserve;
  [arrival, departure].forEach((field) => field.addEventListener("input", () => {
    departure.setCustomValidity("");
    updateBookingLink();
    refreshPromotion();
    checkAvailability();
  }));
  searchForm.addEventListener("submit", (event) => {
    event.preventDefault();
    if (!arrival.value || !departure.value || departure.value <= arrival.value) {
      departure.setCustomValidity(labels.invalidDates);
      departure.reportValidity();
      return;
    }
    departure.setCustomValidity("");
    updateBookingLink();
    checkAvailability();
  });
  checkAvailability();

  const gallery = page.querySelector("[data-room-gallery]");
  const dialog = page.querySelector("[data-room-lightbox]");
  const dialogImage = dialog.querySelector("img");
  dialogImage.width = 900;
  dialogImage.height = 600;
  dialogImage.loading = "lazy";
  const closeButton = dialog.querySelector("[data-lightbox-close]");
  const previousButton = dialog.querySelector("[data-lightbox-previous]");
  const nextButton = dialog.querySelector("[data-lightbox-next]");
  const photos = [room.image, ...config.roomPhotos.filter(
    (image) => image.startsWith("chambre-") && image !== room.image,
  )];
  let activeIndex = 0;
  let pointerStartX = null;
  const roomPhotoAlt = {
    "chambre-deux-lits-simples-01.jpg": {
      fr: "Chambre avec un lit et une literie rose",
      en: "Guest room with a bed and pink bedding",
    },
    "chambre-espace-bureau-01.jpg": {
      fr: "Assiette de salade avec des légumes et un œuf",
      en: "Plate of salad with vegetables and an egg",
    },
    "chambre-lit-blanc-detail-01.jpg": {
      fr: "Assiette de frites avec des accompagnements et des sauces",
      en: "Plate of fries with sides and sauces",
    },
    "chambre-lit-bleu-01.jpg": {
      fr: "Chambre avec un lit et une literie bleu-gris à motifs",
      en: "Guest room with a bed and patterned blue-gray bedding",
    },
    "chambre-lit-bleu-02.jpg": {
      fr: "Salade de légumes verts et de carottes avec du concombre",
      en: "Salad of green vegetables and carrots with cucumber",
    },
    "chambre-lit-bureau-01.jpg": {
      fr: "Chambre avec un lit et un bureau",
      en: "Guest room with a bed and a desk",
    },
    "chambre-lit-bureau-02.jpg": {
      fr: "Chambre avec un lit à literie claire",
      en: "Guest room with a bed dressed in light-colored bedding",
    },
    "chambre-lit-bureau-03.jpg": {
      fr: "Chambre avec un lit à literie rayée bleue et un bureau",
      en: "Guest room with a blue-striped bed and a desk",
    },
    "chambre-lit-bureau-04.jpg": {
      fr: "Chambre avec un grand lit à literie claire",
      en: "Guest room with a large bed dressed in light bedding",
    },
    "chambre-lit-bureau-05.jpg": {
      fr: "Assiette de riz avec de la viande et une sauce",
      en: "Rice served with meat and sauce",
    },
    "chambre-lit-bureau-06.jpg": {
      fr: "Entrée de l’établissement avec son enseigne",
      en: "Guest house entrance with its sign",
    },
    "chambre-lit-detail-01.jpg": {
      fr: "Chambre avec un lit, un fauteuil et un bureau",
      en: "Guest room with a bed, armchair and desk",
    },
    "chambre-lit-double-01.jpg": {
      fr: "Deux assiettes de salade présentées côte à côte",
      en: "Two plates of salad shown side by side",
    },
    "chambre-lit-fauteuil-01.jpg": {
      fr: "Chambre avec un lit et un fauteuil en osier",
      en: "Guest room with a bed and a wicker chair",
    },
    "chambre-lit-fauteuil-02.jpg": {
      fr: "Chambre avec un lit, un bureau et des fauteuils",
      en: "Guest room with a bed, desk and chairs",
    },
    "chambre-lit-fauteuil-03.jpg": {
      fr: "Chambre avec un lit à literie rayée bleue et un espace bureau",
      en: "Guest room with a blue-striped bed and desk area",
    },
    "chambre-lit-raye-01.jpg": {
      fr: "Chambre avec un lit et une literie à motifs",
      en: "Guest room with a bed and patterned bedding",
    },
    "chambre-lit-raye-02.jpg": {
      fr: "Chambre avec un lit à literie rayée",
      en: "Guest room with a bed and striped bedding",
    },
    "chambre-lit-rayures-bleues-01.jpg": {
      fr: "Lit avec une literie rayée bleue",
      en: "Bed with blue-striped bedding",
    },
    "chambre-lit-rose-01.jpg": {
      fr: "Assiette de riz avec de la viande et des sauces",
      en: "Rice served with meat and sauces",
    },
    "chambre-lit-rose-02.jpg": {
      fr: "Chambre avec deux lits simples à literie rayée bleue",
      en: "Guest room with two single beds and blue-striped bedding",
    },
    "chambre-lit-tv-01.jpg": {
      fr: "Couloir intérieur de l’établissement",
      en: "Interior corridor of the guest house",
    },
    "chambre-lit-tv-02.jpg": {
      fr: "Salade de légumes dans un bol orange",
      en: "Vegetable salad in an orange bowl",
    },
    "chambre-lit-vert-01.jpg": {
      fr: "Chambre avec un lit et une literie bleu foncé à motifs",
      en: "Guest room with a bed and dark blue patterned bedding",
    },
    "couloir-interieur-01.jpg": {
      fr: "Chambre avec un lit et une télévision",
      en: "Guest room with a bed and a television",
    },
    "facade-guest-house-01.jpg": {
      fr: "Chambre avec un lit double, des fauteuils et un bureau",
      en: "Guest room with a double bed, armchairs and a desk",
    },
  };
  const photoAlt = (image) => {
    if (image === room.image) {
      return isFrench ? room.imageAltFr : room.imageAltEn;
    }
    const alt = roomPhotoAlt[image];
    return alt
      ? isFrench ? alt.fr : alt.en
      : isFrench ? "Photo d’un espace d’hébergement" : "Guest accommodation photo";
  };
  const showPhoto = (index) => {
    activeIndex = (index + photos.length) % photos.length;
    const image = photos[activeIndex];
    dialogImage.src = `${imageBase}${image}`;
    const dialogSrcset = roomImageSrcset(image);
    if (dialogSrcset) {
      dialogImage.srcset = dialogSrcset;
      dialogImage.sizes = "(max-width: 640px) 92vw, 900px";
    } else {
      dialogImage.removeAttribute("srcset");
      dialogImage.removeAttribute("sizes");
    }
    dialogImage.alt = photoAlt(photos[activeIndex]);
    dialog.querySelector("[data-lightbox-counter]").textContent = `${activeIndex + 1} / ${photos.length}`;
  };
  gallery.replaceChildren(...photos.map((image, index) => {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "room-gallery__item";
    button.setAttribute("aria-label", `${labels.photo} ${index + 1} / ${photos.length}`);
    const photo = document.createElement("img");
    photo.src = `${imageBase}${image}`;
    const gallerySrcset = roomImageSrcset(image);
    if (gallerySrcset) {
      photo.srcset = gallerySrcset;
      photo.sizes = "(max-width: 640px) 92vw, (max-width: 1000px) 45vw, 30vw";
    }
    photo.alt = photoAlt(image);
    photo.width = 900;
    photo.height = 600;
    photo.loading = "lazy";
    photo.decoding = "async";
    button.append(photo);
    button.addEventListener("click", () => {
      showPhoto(index);
      dialog.showModal();
      closeButton.focus();
    });
    return button;
  }));
  mainImage.tabIndex = 0;
  mainImage.setAttribute("role", "button");
  mainImage.setAttribute("aria-label", isFrench ? "Agrandir la photo principale" : "Enlarge main photo");
  mainImage.addEventListener("click", () => {
    showPhoto(0);
    dialog.showModal();
    closeButton.focus();
  });
  mainImage.addEventListener("keydown", (event) => {
    if (event.key === "Enter" || event.key === " ") {
      event.preventDefault();
      mainImage.click();
    }
  });
  closeButton.setAttribute("aria-label", labels.close);
  previousButton.setAttribute("aria-label", labels.previous);
  nextButton.setAttribute("aria-label", labels.next);
  previousButton.addEventListener("click", () => showPhoto(activeIndex - 1));
  nextButton.addEventListener("click", () => showPhoto(activeIndex + 1));
  dialog.addEventListener("click", (event) => {
    if (event.target === dialog) dialog.close();
  });
  dialog.addEventListener("cancel", (event) => {
    event.preventDefault();
    dialog.close();
  });
  dialog.addEventListener("keydown", (event) => {
    if (event.key === "ArrowLeft") showPhoto(activeIndex - 1);
    if (event.key === "ArrowRight") showPhoto(activeIndex + 1);
    if (event.key === "Escape") dialog.close();
  });
  dialogImage.addEventListener("pointerdown", (event) => {
    pointerStartX = event.clientX;
  });
  dialogImage.addEventListener("pointerup", (event) => {
    if (pointerStartX === null) return;
    const delta = event.clientX - pointerStartX;
    pointerStartX = null;
    if (Math.abs(delta) > 40) showPhoto(activeIndex + (delta < 0 ? 1 : -1));
  });
})();
