import { useState } from 'react';
import { Baby, CalendarHeart, HeartHandshake, Lock, MessagesSquare, ShieldCheck, Sparkles, Users } from 'lucide-react';
import { Arrow, Eyebrow } from './components';
import { useWebsite } from './context';
import './business.css';

/** anacan.az/az/biznes/ (Azerbaijani only): Anacan as an employee benefit. Employers buy Premium access
 * for their staff; the company never sees anyone's health data. The request form opens the visitor's
 * mail app (like the contact page); nothing is stored by the site. Prices are given on request. */
const STAGES = [
  { icon: CalendarHeart, kind: 'cycle', title: 'Dövr və qadın sağlamlığı', text: 'Dövr təqvimi, ovulyasiya və simptom qeydləri. Planlaşdırma mərhələsindəki işçilər üçün.' },
  { icon: Sparkles, kind: 'pregnancy', title: 'Hamiləlik', text: 'Həftə-həftə inkişaf, həkim yoxlamaları, analizlər və doğuşa hazırlıq. Hamısı Azərbaycan dilində.' },
  { icon: Baby, kind: 'motherhood', title: 'Dekret və körpənin ilk ili', text: 'Qidalanma, yuxu, peyvənd təqvimi və inkişaf mərhələləri. İşə qayıdış dövründə də yanında.' },
  { icon: HeartHandshake, kind: 'partner', title: 'Atalar və partnyorlar', text: 'Partnyor rejimi ilə ata da prosesdə iştirak edir. Benefit yalnız qadın işçilər üçün deyil.' },
] as const;
const REASONS = [
  ['Dekretdən sonra qayıdışa dəstək', 'Hamiləlik və ilk il işçinin ən çox suala sahib olduğu dövrdür. Etibarlı məlumat və rahat bir köməkçi bu keçidi asanlaşdırır.'],
  ['Ailə dostu iş yeri imici', 'Analığa dəstək işə qəbulda və komandanı saxlamaqda fərq yaradır. Bunu sözdə yox, real xidmətlə göstərin.'],
  ['HR üçün sıfır əlavə iş', 'Biz kodları veririk, işçilər özləri qoşulur. Sistem inteqrasiyası, ayrıca platforma və ya təlim lazım deyil.'],
  ['Yerli dil, yerli kontekst', 'Anacan Bakıda yaradılıb. Məzmun Azərbaycan dilindədir, tətbiq isə 20-dən çox dildə işləyir.'],
] as const;
const STEPS = [
  ['Tanışlıq görüşü', 'Şirkətinizin ölçüsünü, işçilərin ehtiyaclarını və büdcəni müzakirə edirik. Sizə uyğun təklif hazırlayırıq.'],
  ['Kodlar və təqdimat', 'Şirkətə xüsusi aktivləşdirmə kodu və ya QR verilir. İstəsəniz, işçilər üçün qısa onlayn təqdimat keçirik.'],
  ['İşçilər qoşulur', 'İşçi tətbiqi yükləyir, kodu daxil edir və Premium dərhal açılır. Qoşulmaq könüllüdür.'],
  ['Ümumi hesabat', 'Şirkət yalnız neçə kodun aktivləşdiyini görür. Ad, sağlamlıq və ya istifadə detalları paylaşılmır.'],
] as const;
const PACKAGES = [
  { name: 'Premium lisenziyalar', who: 'Kiçik və orta komandalar', items: ['İstənilən sayda işçi üçün Anacan Premium', 'Şirkətə xüsusi kod və ya QR', 'Aktivləşmə sayı üzrə hesabat'] },
  { name: 'Ailə dostu iş yeri', who: 'HR siyasəti olan şirkətlər', highlight: true, items: ['Premium lisenziyalar', 'İşçilər üçün onlayn təqdimat', 'Daxili kommunikasiya üçün hazır materiallar', 'Sabit əlaqə şəxsi'] },
  { name: 'Fərdi tərəfdaşlıq', who: 'Böyük şirkətlər, sığorta və klinikalar', items: ['Müştəri və ya üzv bazanız üçün proqram', 'Birgə brendləşmə imkanı', 'Şərtlər sizinlə birlikdə qurulur'] },
] as const;
const FAQ = [
  ['Şirkət işçilərin sağlamlıq məlumatlarını görəcəkmi?', 'Xeyr. Şirkət yalnız aktivləşdirilmiş kodların ümumi sayını görür. Kimin qoşulduğu, dövr, hamiləlik və ya digər sağlamlıq qeydləri işəgötürənə heç vaxt açılmır.'],
  ['İşçi şirkətdən ayrılsa nə olur?', 'Lisenziya şirkətə bağlıdır və müqavilə şərtlərinə uyğun olaraq başqa işçiyə keçirilə bilər. İşçinin öz qeydləri onun hesabında qalır.'],
  ['Qiymət necə hesablanır?', 'Qiymət işçi sayına, paketə və müddətə görə fərdi hazırlanır. Formu doldurun, 2 iş günü ərzində sizə təklif göndərək.'],
  ['Anacan həkimi əvəz edirmi?', 'Xeyr. Anacan ümumi məlumat və izləmə alətləri verir, diaqnoz qoymur və müalicə təyin etmir. Təcili əlamətlərdə tətbiq həmişə həkimə və ya 103-ə yönləndirir.'],
  ['Yalnız qadın işçilər qoşula bilər?', 'Xeyr. Atalar və partnyorlar da partnyor rejimi ilə qoşula bilər. Kimin qoşulacağına şirkət özü qərar verir.'],
] as const;
const SIZES = ['1–49', '50–249', '250–999', '1000+'] as const;

export default function BusinessPage() {
  const { href } = useWebsite();
  const [status, setStatus] = useState('');
  const send = (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!event.currentTarget.reportValidity()) return;
    const v = new FormData(event.currentTarget), get = (key: string) => String(v.get(key) || '').trim();
    const body = [`Şirkət: ${get('company')}`, `Ad, soyad: ${get('name')}`, `Vəzifə: ${get('role')}`, `E-poçt: ${get('email')}`,
      `Telefon: ${get('phone')}`, `İşçi sayı: ${get('size')}`, '', get('message')].join('\n');
    window.location.href = `mailto:info@anacan.az?subject=${encodeURIComponent(`Korporativ təklif: ${get('company')}`)}&body=${encodeURIComponent(body)}`;
    setStatus('E-poçt tətbiqiniz açıldı. Məktubu göndərin, 2 iş günü ərzində cavab verəcəyik.');
  };
  return <div className="biz">
    <section className="biz-hero">
      <div>
        <Eyebrow>Anacan iş yerində</Eyebrow>
        <h1>Hamiləlikdən körpənin ilk ilinə qədər <em>işçilərinizin yanında.</em></h1>
        <p>Anacan Premium-u işçilərinizə benefit kimi verin. Dövr, hamiləlik, dekret və analıq üçün Azərbaycan dilində bir tətbiq. Şirkət ödəyir, işçi üçün pulsuzdur, sağlamlıq məlumatları isə yalnız işçinin özündə qalır.</p>
        <div className="biz-actions"><a className="biz-primary" href="#teklif">Təklif istəyin<Arrow/></a><a className="site-outline-button" href="#nece-isleyir">Necə işləyir</a></div>
      </div>
      <ul className="biz-hero-facts" aria-label="Qısaca">
        <li><Users size={20} strokeWidth={1.6}/><span><b>İşçi üçün pulsuz</b>Benefiti şirkət ödəyir</span></li>
        <li><Lock size={20} strokeWidth={1.6}/><span><b>Məxfi</b>Şirkət yalnız ümumi sayı görür</span></li>
        <li><MessagesSquare size={20} strokeWidth={1.6}/><span><b>Ana dilində</b>Azərbaycan dili və 20+ dil</span></li>
      </ul>
    </section>

    <section className="site-section">
      <div className="site-section-heading"><div><Eyebrow>Kimə kömək edir</Eyebrow><h2>Hər həyat mərhələsi üçün bir tətbiq</h2><p>Bir işçi planlaşdırma mərhələsindədir, digəri dekretdən qayıdır. Anacan hər ikisi üçündür.</p></div></div>
      <div className="biz-grid biz-grid-4">{STAGES.map(({ icon: Icon, kind, title, text }) => <a className="biz-card" key={kind} href={href(kind)}>
        <Icon size={24} strokeWidth={1.5} aria-hidden="true"/><h3>{title}</h3><p>{text}</p><span className="biz-more">Ətraflı<Arrow diagonal/></span></a>)}</div>
    </section>

    <section className="site-section">
      <div className="site-section-heading"><div><Eyebrow>HR üçün</Eyebrow><h2>Niyə şirkətlər Anacan-ı seçir</h2></div></div>
      <div className="biz-grid biz-grid-2">{REASONS.map(([title, text], index) => <article className="biz-reason" key={title}><span>{String(index + 1).padStart(2, '0')}</span><div><h3>{title}</h3><p>{text}</p></div></article>)}</div>
    </section>

    <section className="site-section" id="nece-isleyir">
      <div className="site-section-heading"><div><Eyebrow>Proses</Eyebrow><h2>Necə işləyir</h2><p>Başlamaq üçün bir görüş kifayətdir.</p></div></div>
      <ol className="biz-steps">{STEPS.map(([title, text]) => <li key={title}><h3>{title}</h3><p>{text}</p></li>)}</ol>
    </section>

    <section className="site-section biz-privacy">
      <ShieldCheck size={32} strokeWidth={1.5} aria-hidden="true"/>
      <div><h2>Sağlamlıq məlumatı işçinindir, şirkətin yox.</h2>
        <p>Benefiti siz ödəyirsiniz, amma işçinin dövr, hamiləlik və ya körpə ilə bağlı qeydlərini heç kim, o cümlədən işəgötürən görmür. Hesabatlarda ad yoxdur, yalnız aktivləşmə sayı var. Məlumatlar heç vaxt satılmır və reklam üçün istifadə olunmur.</p>
        <a className="site-text-link" href={href('privacy')}>Məxfilik siyasəti<Arrow diagonal/></a></div>
    </section>

    <section className="site-section">
      <div className="site-section-heading"><div><Eyebrow>Paketlər</Eyebrow><h2>Komandanıza uyğun format</h2><p>Qiymət işçi sayına və müddətə görə fərdi hazırlanır.</p></div></div>
      <div className="biz-grid biz-grid-3">{PACKAGES.map(item => <article className={`biz-package${'highlight' in item ? ' on' : ''}`} key={item.name}>
        <p className="biz-who">{item.who}</p><h3>{item.name}</h3><ul>{item.items.map(line => <li key={line}>{line}</li>)}</ul>
        <p className="biz-price">Qiymət sorğu ilə</p><a className={'highlight' in item ? 'biz-primary' : 'site-outline-button'} href="#teklif">Təklif istəyin<Arrow/></a></article>)}</div>
    </section>

    <section className="site-section biz-form-wrap" id="teklif">
      <div className="biz-form-intro"><Eyebrow>Əlaqə</Eyebrow><h2>Şirkətiniz üçün təklif alın</h2>
        <p>Formu doldurun. 2 iş günü ərzində sizə fərdi təklif göndərəcəyik və ya qısa görüş təyin edəcəyik.</p>
        <p className="biz-direct">Birbaşa yazın: <a href="mailto:info@anacan.az">info@anacan.az</a></p></div>
      <form className="site-contact-form biz-form" onSubmit={send}>
        <div className="biz-row"><div><label htmlFor="biz-company">Şirkət</label><input id="biz-company" name="company" autoComplete="organization" maxLength={120} required/></div>
          <div><label htmlFor="biz-size">İşçi sayı</label><select id="biz-size" name="size" required defaultValue=""><option value="" disabled>Seçin</option>{SIZES.map(size => <option key={size}>{size}</option>)}</select></div></div>
        <div className="biz-row"><div><label htmlFor="biz-name">Ad, soyad</label><input id="biz-name" name="name" autoComplete="name" maxLength={100} required/></div>
          <div><label htmlFor="biz-role">Vəzifə</label><input id="biz-role" name="role" autoComplete="organization-title" maxLength={100}/></div></div>
        <div className="biz-row"><div><label htmlFor="biz-email">İş e-poçtu</label><input id="biz-email" name="email" type="email" autoComplete="email" maxLength={254} required/></div>
          <div><label htmlFor="biz-phone">Telefon</label><input id="biz-phone" name="phone" type="tel" autoComplete="tel" maxLength={30}/></div></div>
        <label htmlFor="biz-message">Qeyd (istəyə bağlı)</label><textarea id="biz-message" name="message" rows={4} maxLength={2000}/>
        <button type="submit" className="biz-primary">Təklif istəyin<Arrow diagonal/></button>
        <p className="site-input-help">Düymə e-poçt tətbiqinizi hazır məktubla açır. Sayt heç bir məlumatı saxlamır.</p><p role="status">{status}</p>
      </form>
    </section>

    <section className="site-section">
      <div className="site-section-heading"><div><Eyebrow>Suallar</Eyebrow><h2>Tez-tez verilən suallar</h2></div></div>
      <div className="site-faq-list">{FAQ.map(([question, answer]) => <details key={question}><summary>{question}<span aria-hidden="true">+</span></summary><p>{answer}</p></details>)}</div>
    </section>
  </div>;
}
