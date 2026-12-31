(() => {
  'use strict';

  const isLoopbackHost = ['localhost', '127.0.0.1', '::1'].includes(window.location.hostname);
  const API = window.LOAN_API_BASE || (isLoopbackHost ? 'http://127.0.0.1:8000/api' : '/api');
  const byId = (name) => document.getElementById(name);
  const token = () => sessionStorage.getItem('av-token');
  const savedUser = () => {
    try { return JSON.parse(sessionStorage.getItem('av-user') || 'null'); }
    catch { return null; }
  };
  const statuses = {
    SUBMITTED: 'ثبت شده',
    UNDER_REVIEW: 'در حال بررسی',
    NEEDS_FIX: 'نیازمند اصلاح',
    OFFICER_APPROVED: 'تأیید کارشناس',
    APPROVED: 'تأیید نهایی',
    REJECTED: 'رد شده',
    PAID: 'پرداخت شده',
    AUTO_ESCALATED: 'ارجاع خودکار',
  };
  const statusHelp = {
    SUBMITTED: 'درخواست در صف کارشناس است.',
    UNDER_REVIEW: 'کارشناس در حال بررسی اطلاعات است.',
    NEEDS_FIX: 'اطلاعات باید طبق توضیح کارشناس اصلاح و دوباره ارسال شود.',
    OFFICER_APPROVED: 'کارشناس تأیید کرده است؛ تصمیم نهایی با مدیر است.',
    APPROVED: 'درخواست تأیید نهایی شده و منتظر ثبت پرداخت آزمایشی است.',
    REJECTED: 'رسیدگی پایان یافته است. دلیل تصمیم در تاریخچه دیده می‌شود.',
    PAID: 'پرداخت آزمایشی ثبت شده و برنامه اقساط آماده است.',
    AUTO_ESCALATED: 'درخواست بیش از ۷۲ ساعت در صف مانده و اکنون برای بررسی علامت‌گذاری شده است.',
  };
  const roleNames = { applicant: 'متقاضی', officer: 'کارشناس', manager: 'مدیر', reporter: 'گزارش‌گر' };
  const digits = (value) => String(value ?? '')
    .replace(/[۰-۹]/g, (char) => '۰۱۲۳۴۵۶۷۸۹'.indexOf(char))
    .replace(/[٠-٩]/g, (char) => '٠١٢٣٤٥٦٧٨٩'.indexOf(char));
  const escapeHtml = (value) => String(value ?? '').replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[char]);
  const formatNumber = (value) => Number(value || 0).toLocaleString('fa-IR');
  const formatMoney = (value) => `${formatNumber(value)} تومان`;
  const statusLabel = (value) => statuses[value] || 'وضعیت نامشخص';

  class ApiError extends Error {
    constructor(message, statusCode, details = []) {
      super(message);
      this.name = 'ApiError';
      this.statusCode = statusCode;
      this.details = details;
    }
  }

  function showMessage(message, isError = false) {
    const target = byId('message');
    if (!target) return;
    target.className = message ? `notice ${isError ? 'error' : 'success'}` : '';
    target.textContent = message;
  }

  async function request(path, { method = 'GET', body } = {}) {
    const headers = { Accept: 'application/json' };
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    if (token()) headers.Authorization = `Bearer ${token()}`;

    let response;
    try {
      response = await fetch(`${API}${path}`, {
        method,
        headers,
        body: body === undefined ? undefined : JSON.stringify(body),
      });
    } catch {
      const error = new ApiError('ارتباط با API برقرار نشد. بررسی کنید run-system.bat فعال باشد.');
      error.offline = true;
      throw error;
    }

    let data = {};
    try { data = await response.json(); } catch { /* a missing JSON body is handled below */ }
    if (!response.ok) {
      if (response.status === 401 && token()) {
        sessionStorage.removeItem('av-token');
        sessionStorage.removeItem('av-user');
        if (byId('app')) window.location.replace('login.html?expired=1');
      }
      const details = Array.isArray(data.detail) ? data.detail : [];
      const message = details.length
        ? details.map((item) => item.msg || 'ورودی نامعتبر است.').join('، ')
        : (data.detail || `درخواست انجام نشد (${response.status}).`);
      throw new ApiError(message, response.status, details);
    }
    return data;
  }

  function showApiError(error, form) {
    showMessage(error.message || 'خطای نامشخص؛ دوباره تلاش کنید.', true);
    if (!form || !error.details?.length) return;
    const aliases = {
      'guarantors.0.name': 'gname0',
      'guarantors.0.national_code': 'gcode0',
      'guarantors.1.name': 'gname1',
      'guarantors.1.national_code': 'gcode1',
    };
    for (const item of error.details) {
      const key = item.field || (item.loc || []).filter((part) => part !== 'body').join('.');
      const name = aliases[key] || key;
      const field = form.elements.namedItem(name);
      if (field && 'setCustomValidity' in field) {
        field.setCustomValidity(item.msg || 'مقدار این فیلد معتبر نیست.');
        field.addEventListener('input', () => field.setCustomValidity(''), { once: true });
      }
    }
  }

  function inputField(label, name, type = 'text', attributes = '') {
    return `<label class="field">${label}<input name="${name}" type="${type}" ${attributes} required></label>`;
  }

  function renderLogin() {
    const form = byId('login');
    if (!form) return;
    if (new URLSearchParams(location.search).has('expired')) {
      showMessage('نشست شما پایان یافته است. دوباره وارد شوید.', true);
    }
    form.addEventListener('submit', async (event) => {
      event.preventDefault();
      const button = form.querySelector('button[type="submit"], button:not([type])');
      button.disabled = true;
      try {
        const result = await request('/auth/login', {
          method: 'POST',
          body: Object.fromEntries(new FormData(form)),
        });
        sessionStorage.setItem('av-token', result.access_token);
        sessionStorage.setItem('av-user', JSON.stringify(result.user));
        location.href = 'portal.html';
      } catch (error) {
        showApiError(error, form);
      } finally {
        button.disabled = false;
      }
    });

    const register = byId('register');
    register?.addEventListener('submit', async (event) => {
      event.preventDefault();
      const button = register.querySelector('button');
      button.disabled = true;
      try {
        await request('/auth/register', {
          method: 'POST',
          body: Object.fromEntries(new FormData(register)),
        });
        register.reset();
        showMessage('حساب متقاضی ساخته شد. اکنون با همان ایمیل وارد شوید.');
      } catch (error) {
        showApiError(error, register);
      } finally {
        button.disabled = false;
      }
    });
  }

  function renderFrame(root, currentUser, content) {
    const who = byId('who');
    if (who) who.textContent = `${currentUser.name || currentUser.email} · ${roleNames[currentUser.role]}`;
    const pageTitle = currentUser.role === 'applicant'
      ? 'پرونده‌های من'
      : currentUser.role === 'reporter' ? 'گزارش صندوق' : 'میز رسیدگی';
    document.title = `${pageTitle} | آسان‌وام`;
    byId('logout')?.addEventListener('click', () => {
      sessionStorage.removeItem('av-token');
      sessionStorage.removeItem('av-user');
      location.href = 'login.html';
    });
    root.classList.remove('loading');
    root.innerHTML = content;
  }

  async function openPortal() {
    const root = byId('app');
    if (!root) return;
    if (!token()) {
      location.replace('login.html');
      return;
    }
    root.classList.add('loading');
    root.innerHTML = '<p>در حال بررسی نشست و دریافت اطلاعات حساب…</p>';
    try {
      const currentUser = await request('/auth/me');
      sessionStorage.setItem('av-user', JSON.stringify(currentUser));
      if (currentUser.role === 'reporter') return renderReporter(root, currentUser);
      if (['officer', 'manager'].includes(currentUser.role)) return renderStaff(root, currentUser);
      if (currentUser.role === 'applicant') return renderApplicant(root, currentUser);
      sessionStorage.clear();
      location.replace('login.html');
    } catch (error) {
      root.classList.remove('loading');
      if (error.statusCode === 401) return;
      showApiError(error);
      root.innerHTML = '<button class="btn" id="retry-portal">تلاش دوباره</button>';
      byId('retry-portal').addEventListener('click', openPortal);
    }
  }

  async function renderReporter(root, currentUser) {
    renderFrame(root, currentUser, '<h1>گزارش صندوق</h1><p>این حساب فقط آمار کلی را می‌بیند.</p><div id="report-content">در حال دریافت آمار…</div>');
    const content = byId('report-content');
    try {
      const report = await request('/reporter/summary');
      content.innerHTML = `
        <div class="grid">
          <article class="card"><small>تعداد درخواست‌ها</small><h2>${formatNumber(report.total_loans)}</h2></article>
          <article class="card"><small>مجموع مبلغ درخواست‌ها</small><h2>${formatMoney(report.total_amount)}</h2></article>
          <article class="card"><small>مجموع پرداخت‌ها</small><h2>${formatMoney(report.paid_amount)}</h2></article>
        </div>
        <section class="panel"><h2>تعداد پرونده‌ها بر اساس وضعیت</h2>
          ${Object.entries(report.counts).map(([key, value]) => `<p class="row"><span>${statusLabel(key)}</span><b>${formatNumber(value)}</b></p>`).join('')}
        </section>`;
    } catch (error) {
      content.innerHTML = '<button class="btn" id="retry-report">دریافت دوباره آمار</button>';
      byId('retry-report').addEventListener('click', () => renderReporter(root, currentUser));
      showApiError(error);
    }
  }

  function renderApplicant(root, currentUser) {
    renderFrame(root, currentUser, `
      <div class="row"><div><p class="muted">پرتال متقاضی</p><h1>سلام ${escapeHtml(currentUser.name)}، خوش آمدی</h1>
        <p>سقف اعتبار: ${formatMoney(Math.max(0, currentUser.credit_score) * 100000)}</p></div>
        <button class="btn" id="new-loan">ثبت درخواست</button></div>
      <div id="form-slot"></div>
      <section class="panel"><h2>درخواست‌های من</h2><div id="loan-list">در حال دریافت درخواست‌ها…</div></section>`);
    byId('new-loan').addEventListener('click', () => showLoanForm(currentUser));
    loadApplicantLoans(currentUser);
  }

  async function loadApplicantLoans(currentUser) {
    const list = byId('loan-list');
    if (!list) return;
    list.textContent = 'در حال دریافت درخواست‌ها…';
    try {
      const loans = await request('/loans/mine');
      if (!loans.length) {
        list.innerHTML = '<p>هنوز درخواستی ثبت نکرده‌ای. برای شروع، «ثبت درخواست» را انتخاب کن.</p>';
        return;
      }
      list.innerHTML = loans.map((loan) => `
        <article class="card"><div class="row"><b>پروندهٔ AV-${formatNumber(loan.id)}</b>
        <span class="status">${statusLabel(loan.status)}</span></div>
        <p>${escapeHtml(loan.purpose)} · ${formatMoney(loan.amount)} · ${formatNumber(loan.months_count)} ماه</p>
        <p class="muted">${statusHelp[loan.status] || ''}</p>
        <button class="btn secondary" data-loan-id="${loan.id}">مشاهدهٔ جزئیات</button></article>`).join('');
      list.querySelectorAll('[data-loan-id]').forEach((button) => {
        button.addEventListener('click', () => showApplicantDetail(currentUser, Number(button.dataset.loanId)));
      });
    } catch (error) {
      list.innerHTML = '<button class="btn secondary" id="retry-loans">دریافت دوبارهٔ درخواست‌ها</button>';
      byId('retry-loans').addEventListener('click', () => loadApplicantLoans(currentUser));
      showApiError(error);
    }
  }

  function showLoanForm(currentUser, loan = null) {
    const slot = byId('form-slot');
    const guarantors = loan?.guarantors || [];
    const loanAmount = loan ? String(loan.amount) : '';
    slot.innerHTML = `
      <form class="panel stack" id="loan-form">
        <h2>${loan ? 'اصلاح درخواست' : 'درخواست وام'}</h2>
        <div class="form-grid">
          ${inputField('مبلغ (تومان)', 'amount', 'text', `inputmode="numeric" autocomplete="off" pattern="[0-9۰-۹٠-٩٬,]+" maxlength="20" value="${escapeHtml(loanAmount)}"`)}
          <label class="field">مدت بازپرداخت<select name="months_count">${Array.from({ length: 60 }, (_, index) => {
            const value = index + 1;
            return `<option value="${value}" ${(loan?.months_count || 12) === value ? 'selected' : ''}>${formatNumber(value)} ماه</option>`;
          }).join('')}</select></label>
        </div>
        <label class="field">هدف دریافت وام<textarea name="purpose" maxlength="1000" required>${escapeHtml(loan?.purpose || '')}</textarea></label>
        <div class="form-grid">${[0, 1].map((index) => `
          <fieldset><legend>ضامن ${formatNumber(index + 1)}</legend>
            ${inputField('نام و نام خانوادگی ساختگی', `gname${index}`, 'text', `maxlength="150" value="${escapeHtml(guarantors[index]?.name || '')}"`)}
            ${inputField('کد ملی ساختگی ۱۰ رقمی', `gcode${index}`, 'text', `inputmode="numeric" pattern="[0-9۰-۹٠-٩]{10}" maxlength="10" value="${escapeHtml(guarantors[index]?.national_code || '')}"`)}
          </fieldset>`).join('')}</div>
        <p class="muted">در نسخهٔ آموزشی از اطلاعات ساختگی استفاده کن. سقف حساب: ${formatMoney(Math.max(0, currentUser.credit_score) * 100000)}</p>
        <div class="row"><button class="btn" type="submit">${loan ? 'ذخیره و ارسال مجدد' : 'ثبت درخواست'}</button>
          <button type="button" class="btn secondary" id="cancel-form">انصراف</button></div>
      </form>`;
    byId('cancel-form').addEventListener('click', () => slot.replaceChildren());
    const form = byId('loan-form');
    form.addEventListener('submit', async (event) => {
      event.preventDefault();
      form.querySelectorAll('input').forEach((input) => input.setCustomValidity(''));
      const button = form.querySelector('[type="submit"]');
      button.disabled = true;
      const fields = Object.fromEntries(new FormData(form));
      const amountText = digits(fields.amount).replace(/[٬,\s]/g, '');
      const payload = {
        amount: Number(amountText),
        purpose: fields.purpose.trim(),
        months_count: Number(digits(fields.months_count)),
        guarantors: [0, 1].map((index) => ({
          name: fields[`gname${index}`].trim(),
          national_code: digits(fields[`gcode${index}`]),
        })),
      };
      try {
        const result = await request(loan ? `/loans/${loan.id}` : '/loans', {
          method: loan ? 'PATCH' : 'POST',
          body: payload,
        });
        showMessage(`درخواست ثبت شد. کد پیگیری AV-${formatNumber(result.id)}`);
        slot.replaceChildren();
        await loadApplicantLoans(currentUser);
        await showApplicantDetail(currentUser, result.id);
      } catch (error) {
        showApiError(error, form);
        if (error.offline) {
          const check = document.createElement('button');
          check.type = 'button';
          check.className = 'btn secondary';
          check.textContent = 'پیش از ارسال دوباره، فهرست را بررسی کن';
          check.addEventListener('click', () => loadApplicantLoans(currentUser));
          form.append(check);
        }
      } finally {
        button.disabled = false;
      }
    });
    slot.scrollIntoView({ behavior: 'smooth', block: 'start' });
  }

  async function showApplicantDetail(currentUser, loanId) {
    const slot = byId('form-slot');
    slot.innerHTML = '<section class="panel">در حال دریافت جزئیات پرونده…</section>';
    try {
      const loan = await request(`/loans/${loanId}`);
      const steps = ['ثبت', 'کارشناس', 'مدیر', 'پرداخت'];
      const activeStep = ['SUBMITTED', 'AUTO_ESCALATED'].includes(loan.status) ? 0
        : ['UNDER_REVIEW', 'NEEDS_FIX', 'REJECTED'].includes(loan.status) ? 1
          : loan.status === 'OFFICER_APPROVED' ? 2 : loan.status === 'APPROVED' ? 3 : 4;
      slot.innerHTML = `
        <section class="panel"><div class="row"><h2>پرونده AV-${formatNumber(loan.id)}</h2><span class="status">${statusLabel(loan.status)}</span></div>
          <p>${escapeHtml(loan.purpose)} · ${formatMoney(loan.amount)} · ${formatNumber(loan.months_count)} ماه</p>
          <p>${statusHelp[loan.status] || ''}</p>
          <div class="timeline" aria-label="مراحل درخواست">${steps.map((step, index) => `<span class="${index <= activeStep ? 'done' : ''}">${step}</span>`).join('')}</div>
          ${loan.rejection_reason ? `<p class="notice">توضیح کارشناس یا دلیل تصمیم: ${escapeHtml(loan.rejection_reason)}</p>` : ''}
          <h3>تاریخچهٔ وضعیت</h3>
          <ol>${loan.history.map((entry) => `<li>${statusLabel(entry.new_status)} · ${escapeHtml(entry.changed_by_name || 'سیستم')} · ${escapeHtml(new Date(entry.created_at).toLocaleString('fa-IR'))}${entry.note ? ` · ${escapeHtml(entry.note)}` : ''}</li>`).join('')}</ol>
          ${loan.installments.length ? `<h3>برنامهٔ اقساط</h3><div class="scroll"><table><thead><tr><th>سررسید</th><th>مبلغ</th><th>وضعیت</th></tr></thead><tbody>${loan.installments.map((installment) => `<tr><td>${escapeHtml(installment.due_date)}</td><td>${formatMoney(installment.amount)}</td><td>${installment.is_paid ? 'پرداخت شده' : 'پرداخت نشده'}</td></tr>`).join('')}</tbody></table></div>` : ''}
          ${loan.status === 'NEEDS_FIX' ? '<button class="btn" id="edit-loan">اصلاح درخواست</button>' : ''}
        </section>`;
      byId('edit-loan')?.addEventListener('click', () => showLoanForm(currentUser, loan));
      slot.scrollIntoView({ behavior: 'smooth', block: 'start' });
    } catch (error) {
      slot.innerHTML = '<button class="btn secondary" id="retry-detail">دریافت دوبارهٔ جزئیات</button>';
      byId('retry-detail').addEventListener('click', () => showApplicantDetail(currentUser, loanId));
      showApiError(error);
    }
  }

  async function renderStaff(root, currentUser) {
    renderFrame(root, currentUser, `
      <h1>میز رسیدگی · ${roleNames[currentUser.role]}</h1>
      <p>هر تصمیم مجاز در سرور کنترل و در تاریخچهٔ پرونده ثبت می‌شود.</p>
      <section class="panel"><div class="toolbar">
        <label class="field">کد پیگیری<input id="search-id" type="search" inputmode="numeric" aria-label="جست‌وجوی دقیق کد پیگیری" placeholder="شناسهٔ پرونده"></label>
        <label class="field">وضعیت<select id="status-filter"><option value="">همه وضعیت‌ها</option>${Object.entries(statuses).map(([key, label]) => `<option value="${key}">${label}</option>`).join('')}</select></label>
        <button class="btn secondary" id="search-loans">جست‌وجو</button>
        <button class="btn secondary" id="reset-filters">پاک کردن فیلترها</button>
      </div><div id="staff-list">در حال دریافت صف…</div>
      <div class="row"><button class="btn secondary" id="previous-page">صفحهٔ قبل</button><span id="page-summary"></span><button class="btn secondary" id="next-page">صفحهٔ بعد</button></div></section>`);
    let page = 1;
    const load = async () => {
      const list = byId('staff-list');
      list.textContent = 'در حال دریافت صف…';
      const rawId = digits(byId('search-id').value).trim();
      if (rawId && !/^[1-9][0-9]*$/.test(rawId)) {
        showMessage('کد پیگیری باید یک شناسهٔ عددی مثبت باشد.', true);
        list.textContent = 'برای دیدن نتایج، کد پیگیری را اصلاح یا پاک کنید.';
        return;
      }
      try {
        const params = new URLSearchParams({ page: String(page), page_size: '20' });
        const status = byId('status-filter').value;
        if (status) params.set('status', status);
        if (rawId) params.set('loan_id', rawId);
        const result = await request(`/officer/loans?${params}`);
        list.innerHTML = result.items.length ? `
          <div class="scroll"><table><thead><tr><th>پرونده</th><th>متقاضی</th><th>مبلغ</th><th>وضعیت</th><th>جزئیات</th></tr></thead>
          <tbody>${result.items.map((loan) => `<tr><td>AV-${formatNumber(loan.id)}</td><td>${escapeHtml(loan.applicant_name)}</td><td>${formatMoney(loan.amount)}</td><td>${statusLabel(loan.status)}</td><td><button class="btn secondary" data-staff-loan="${loan.id}">بازکردن</button></td></tr>`).join('')}</tbody></table></div>`
          : '<p>برای این فیلتر پرونده‌ای پیدا نشد.</p>';
        list.querySelectorAll('[data-staff-loan]').forEach((button) => button.addEventListener('click', () => showStaffDetail(currentUser, Number(button.dataset.staffLoan))));
        byId('page-summary').textContent = `صفحهٔ ${formatNumber(page)} · ${formatNumber(result.total)} پرونده`;
        byId('previous-page').disabled = page <= 1;
        byId('next-page').disabled = page * result.page_size >= result.total;
      } catch (error) {
        list.innerHTML = '<button class="btn secondary" id="retry-staff-list">دریافت دوبارهٔ صف</button>';
        byId('retry-staff-list').addEventListener('click', load);
        showApiError(error);
      }
    };
    byId('search-loans').addEventListener('click', () => { page = 1; load(); });
    byId('status-filter').addEventListener('change', () => { page = 1; load(); });
    byId('search-id').addEventListener('keydown', (event) => {
      if (event.key === 'Enter') { page = 1; load(); }
    });
    byId('reset-filters').addEventListener('click', () => {
      byId('search-id').value = '';
      byId('status-filter').value = '';
      page = 1;
      load();
    });
    byId('previous-page').addEventListener('click', () => { if (page > 1) { page -= 1; load(); } });
    byId('next-page').addEventListener('click', () => { page += 1; load(); });
    load();
  }

  async function showStaffDetail(currentUser, loanId) {
    try {
      const loan = await request(`/loans/${loanId}`);
      const actions = [];
      const addAction = (label, nextStatus, needsNote = false) => actions.push(`
        <form class="action-form" data-next-status="${nextStatus}">
          ${needsNote ? '<label class="field">یادداشت لازم<input name="note" maxlength="1000" required></label>' : ''}
          <button class="btn" type="submit">${label}</button>
        </form>`);
      if (currentUser.role === 'officer') {
        if (['SUBMITTED', 'AUTO_ESCALATED'].includes(loan.status)) addAction('شروع بررسی', 'UNDER_REVIEW');
        if (loan.status === 'UNDER_REVIEW') {
          addAction('درخواست اصلاح', 'NEEDS_FIX', true);
          addAction('رد درخواست', 'REJECTED', true);
          addAction('تأیید کارشناسی', 'OFFICER_APPROVED');
        }
      }
      if (currentUser.role === 'manager' && loan.status === 'OFFICER_APPROVED') {
        addAction('تأیید نهایی', 'APPROVED');
        addAction('رد با دلیل', 'REJECTED', true);
      }
      const container = document.createElement('section');
      container.className = 'panel';
      container.innerHTML = `
        <div class="row"><h2>پرونده AV-${formatNumber(loan.id)}</h2><span class="status">${statusLabel(loan.status)}</span></div>
        <p>${escapeHtml(loan.applicant_name)} · ${formatMoney(loan.amount)} · ${escapeHtml(loan.purpose)} · ${formatNumber(loan.months_count)} ماه</p>
        <p>${statusHelp[loan.status] || ''}</p>
        <h3>تضمین‌کنندگان</h3><ul>${loan.guarantors.map((guarantor) => `<li>${escapeHtml(guarantor.name)} · ${escapeHtml(guarantor.national_code)}</li>`).join('')}</ul>
        <h3>تاریخچهٔ وضعیت</h3><ol>${loan.history.map((entry) => `<li>${statusLabel(entry.new_status)} · ${escapeHtml(entry.changed_by_name || 'سیستم')} · ${escapeHtml(entry.note || '—')}</li>`).join('')}</ol>
        ${actions.join('')}
        ${currentUser.role === 'manager' && loan.status === 'APPROVED' ? '<button class="btn" id="pay-loan">ثبت پرداخت آزمایشی و ایجاد اقساط</button>' : ''}`;
      const list = byId('staff-list');
      list.prepend(container);
      container.scrollIntoView({ behavior: 'smooth', block: 'start' });
      container.querySelectorAll('.action-form').forEach((form) => form.addEventListener('submit', async (event) => {
        event.preventDefault();
        const button = form.querySelector('button');
        button.disabled = true;
        try {
          await request(`/loans/${loanId}/status`, {
            method: 'PATCH',
            body: { new_status: form.dataset.nextStatus, ...(form.elements.note ? { note: form.elements.note.value } : {}) },
          });
          showMessage('وضعیت تغییر کرد و در تاریخچه ثبت شد.');
          container.remove();
          byId('search-loans').click();
        } catch (error) {
          showApiError(error, form);
          button.disabled = false;
        }
      }));
      byId('pay-loan')?.addEventListener('click', async (event) => {
        const button = event.currentTarget;
        button.disabled = true;
        try {
          await request(`/loans/${loanId}/pay`, { method: 'POST' });
          showMessage('پرداخت آزمایشی و اقساط ثبت شدند.');
          container.remove();
          byId('search-loans').click();
        } catch (error) {
          showApiError(error);
          button.disabled = false;
        }
      });
    } catch (error) {
      showApiError(error);
    }
  }

  renderLogin();
  openPortal();
})();
