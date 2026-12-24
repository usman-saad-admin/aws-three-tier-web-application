(() => {
  const API_BASE = "/api";

  const el = {
    badgeApi: document.getElementById("badge-api"),
    badgeDb: document.getElementById("badge-db"),
    alertBanner: document.getElementById("alert-banner"),
    footerEnv: document.getElementById("footer-env"),
    kpiTotal: document.getElementById("kpi-total"),
    kpiOpen: document.getElementById("kpi-open"),
    kpiProgress: document.getElementById("kpi-progress"),
    kpiResolved: document.getElementById("kpi-resolved"),
    kpiCritical: document.getElementById("kpi-critical"),
    createForm: document.getElementById("create-form"),
    filterSearch: document.getElementById("filter-search"),
    filterCategory: document.getElementById("filter-category"),
    filterStatus: document.getElementById("filter-status"),
    btnRefresh: document.getElementById("btn-refresh"),
    tbody: document.getElementById("items-tbody"),
  };

  function showError(message) {
    el.alertBanner.textContent = message;
    el.alertBanner.classList.remove("hidden");
  }

  function clearError() {
    el.alertBanner.textContent = "";
    el.alertBanner.classList.add("hidden");
  }

  async function apiRequest(path, options = {}) {
    const response = await fetch(`${API_BASE}${path}`, {
      headers: { "Content-Type": "application/json", ...(options.headers || {}) },
      ...options,
    });
    if (!response.ok) {
      let detail = `HTTP ${response.status}`;
      try {
        const body = await response.json();
        detail = body.detail || body.error || detail;
      } catch (_) {}
      throw new Error(typeof detail === "string" ? detail : JSON.stringify(detail));
    }
    if (response.status === 204) return null;
    return response.json();
  }

  async function refreshHealth() {
    try {
      const api = await apiRequest("/health");
      el.badgeApi.textContent = `API: Healthy (${api.environment})`;
      el.badgeApi.className = "badge badge-ok";
      el.footerEnv.textContent = `Host: ${api.hostname}`;
    } catch (err) {
      el.badgeApi.textContent = "API: Unreachable";
      el.badgeApi.className = "badge badge-err";
    }

    try {
      const db = await apiRequest("/health/db");
      const tlsLabel = db.ssl_in_use ? "TLS" : "No TLS";
      el.badgeDb.textContent = `RDS PostgreSQL: Connected (${tlsLabel})`;
      el.badgeDb.className = "badge badge-ok";
    } catch (err) {
      el.badgeDb.textContent = "RDS PostgreSQL: Degraded";
      el.badgeDb.className = "badge badge-err";
    }
  }

  async function refreshSummary() {
    const data = await apiRequest("/summary");
    el.kpiTotal.textContent = data.total;
    el.kpiOpen.textContent = data.open;
    el.kpiProgress.textContent = data.in_progress;
    el.kpiResolved.textContent = data.resolved;
    el.kpiCritical.textContent = data.critical_open;
  }

  function renderItems(items) {
    el.tbody.innerHTML = "";
    if (!items.length) {
      const tr = document.createElement("tr");
      const td = document.createElement("td");
      td.colSpan = 7;
      td.className = "empty";
      td.textContent = "No operational records match the current filter.";
      tr.appendChild(td);
      el.tbody.appendChild(tr);
      return;
    }

    const nextStatusMap = { Open: "In Progress", "In Progress": "Resolved", Resolved: "Open" };

    items.forEach((item) => {
      const tr = document.createElement("tr");

      const tdId = document.createElement("td");
      tdId.textContent = `#${item.id}`;

      const tdTitle = document.createElement("td");
      const strong = document.createElement("strong");
      strong.textContent = item.title;
      tdTitle.appendChild(strong);
      if (item.notes) {
        const notes = document.createElement("span");
        notes.className = "notes-preview";
        notes.textContent = item.notes;
        tdTitle.appendChild(notes);
      }

      const tdCat = document.createElement("td");
      tdCat.textContent = item.category;

      const tdOwner = document.createElement("td");
      tdOwner.textContent = item.owner;

      const tdPrio = document.createElement("td");
      const prioPill = document.createElement("span");
      prioPill.className = `pill pill-${item.priority}`;
      prioPill.textContent = item.priority;
      tdPrio.appendChild(prioPill);

      const tdStatus = document.createElement("td");
      tdStatus.textContent = item.status;

      const tdActions = document.createElement("td");
      const btnAdvance = document.createElement("button");
      btnAdvance.className = "btn btn-secondary btn-sm";
      btnAdvance.textContent = `Mark ${nextStatusMap[item.status]}`;
      btnAdvance.addEventListener("click", async () => {
        try {
          clearError();
          await apiRequest(`/items/${item.id}`, {
            method: "PATCH",
            body: JSON.stringify({ status: nextStatusMap[item.status] }),
          });
          await refreshAll();
        } catch (err) {
          showError(`Failed to update record #${item.id}: ${err.message}`);
        }
      });

      const btnDelete = document.createElement("button");
      btnDelete.className = "btn btn-danger btn-sm";
      btnDelete.textContent = "Delete";
      btnDelete.addEventListener("click", async () => {
        try {
          clearError();
          await apiRequest(`/items/${item.id}`, { method: "DELETE" });
          await refreshAll();
        } catch (err) {
          showError(`Failed to delete record #${item.id}: ${err.message}`);
        }
      });

      tdActions.append(btnAdvance, btnDelete);
      tr.append(tdId, tdTitle, tdCat, tdOwner, tdPrio, tdStatus, tdActions);
      el.tbody.appendChild(tr);
    });
  }

  async function refreshItems() {
    const params = new URLSearchParams();
    if (el.filterStatus.value) params.set("status", el.filterStatus.value);
    if (el.filterCategory.value) params.set("category", el.filterCategory.value);
    if (el.filterSearch.value.trim()) params.set("search", el.filterSearch.value.trim());
    const qs = params.toString() ? `?${params.toString()}` : "";
    const items = await apiRequest(`/items${qs}`);
    renderItems(items);
  }

  async function refreshAll() {
    clearError();
    await refreshHealth();
    try {
      await Promise.all([refreshSummary(), refreshItems()]);
    } catch (err) {
      showError(`Unable to load operational data: ${err.message}`);
    }
  }

  el.createForm.addEventListener("submit", async (event) => {
    event.preventDefault();
    clearError();
    const formData = new FormData(el.createForm);
    const payload = {
      title: formData.get("title"),
      category: formData.get("category"),
      owner: formData.get("owner"),
      priority: formData.get("priority"),
      notes: formData.get("notes") || "",
    };
    try {
      await apiRequest("/items", { method: "POST", body: JSON.stringify(payload) });
      el.createForm.reset();
      await refreshAll();
    } catch (err) {
      showError(`Failed to create record: ${err.message}`);
    }
  });

  el.filterCategory.addEventListener("change", refreshAll);
  el.filterStatus.addEventListener("change", refreshAll);
  el.filterSearch.addEventListener("input", () => {
    clearTimeout(window.__ctSearchTimer);
    window.__ctSearchTimer = setTimeout(refreshAll, 250);
  });
  el.btnRefresh.addEventListener("click", refreshAll);

  refreshAll();
})();
