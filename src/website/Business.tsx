import { useState } from 'react';
import { Check, Lock, MessagesSquare, ShieldCheck, Users } from 'lucide-react';
import { Arrow, Eyebrow } from './components';
import { useWebsite } from './context';
import './business.css';

/** anacan.az/az/biznes/ (Azerbaijani only): Anacan Premium as part of an employer's social package.
 * The company pays, the employee's health data never reaches the employer. The request form opens the
 * visitor's mail app (like the contact page); nothing is stored by the site. Prices are given on request.
 * Photos: /website/images/biznes/ (generated illustrations, no real people). */
const IMG = '/website/images/biznes/';
const STAGES = [
  { kind: 'cycle', img: 'stage-cycle', title: 'Ailə planlaması', text: 'Menstrual dövr təqvimi, ovulyasiya günləri və sağlamlıq qeydləri bir yerdə.' },
  { kind: 'pregnancy', img: 'stage-pregnancy', title: 'Hamiləlik', text: 'Həftəbəhəftə inkişaf, həkim müayinələri, analizlər və doğuşa hazırlıq.' },
  { kind: 'motherhood', img: 'stage-maternity', title: 'Analıq məzuniyyəti və ilk il', text: 'Qidalanma, yuxu, peyvənd təqvimi və körpənin inkişaf mərhələləri.' },
  { kind: 'partner', img: 'stage-father', title: 'Atalar', text: 'Ata da tətbiqə qoşulur, hər mərhələdə həyat yoldaşının yanında olur.' },
] as const;
const REASONS = [
  ['Analıq məzuniyyətindən sonra rahat qayıdış', 'Hamiləlik və körpənin ilk ili işçinin ən çox sualla üzləşdiyi dövrdür. Etibarlı məlumat və gündəlik köməkçi bu keçidi xeyli asanlaşdırır.'],
  ['Ailəyə dost işəgötürən nüfuzu', 'Analığa real dəstək yeni əməkdaş cəlb etməkdə və komandanı qorumaqda fərq yaradır. Bunu sözlə deyil, işlə göstərin.'],
  ['İnsan resursları şöbəsinə əlavə yük yoxdur', 'Kodları biz təqdim edirik, işçilər özləri qoşulur. Heç bir sistem quraşdırılması və ya ayrıca təlim tələb olunmur.'],
  ['Yerli dil, yerli həyat', 'Anacan Bakıda yaradılıb. Məzmun Azərbaycan dilində, yerli səhiyyə qaydaları və ailə ənənələri nəzərə alınaraq hazırlanır.'],
] as const;
const STEPS = [
  ['Tanışlıq görüşü', 'Komandanızın ölçüsünü, ehtiyaclarını və büdcənizi öyrənirik, sizə uyğun təklif hazırlayırıq.'],
  ['Aktivləşdirmə kodu', 'Şirkətinizə xüsusi kod və QR kod verilir. İstəsəniz, işçilər üçün qısa onlayn tanışlıq keçiririk.'],
  ['İşçilər qoşulur', 'İşçi tətbiqi yükləyir, kodu daxil edir və Premium imkanlar dərhal açılır. Qoşulmaq könüllüdür.'],
  ['Ümumi hesabat', 'Şirkət yalnız neçə kodun aktivləşdiyini görür. Ad, sağlamlıq qeydləri və istifadə təfərrüatları paylaşılmır.'],
] as const;
const PACKAGES = [
  { name: 'Əsas', who: 'Kiçik və orta komandalar', items: ['İstədiyiniz sayda işçi üçün Anacan Premium', 'Şirkətə xüsusi kod və QR kod', 'Aktivləşmə sayı üzrə dövri hesabat'] },
  { name: 'Ailəyə dost iş yeri', who: 'Sosial paketi olan şirkətlər', highlight: true, items: ['Əsas paketin bütün imkanları', 'İşçilər üçün onlayn tanışlıq görüşü', 'Daxili elanlar üçün hazır mətnlər və şəkillər', 'Şirkətinizə ayrılmış əlaqə şəxsi'] },
  { name: 'Xüsusi əməkdaşlıq', who: 'Böyük şirkətlər, sığorta və klinikalar', items: ['Müştəri və ya üzv bazanız üçün proqram', 'Şirkətinizin adı ilə birgə təqdimat', 'Şərtlər sizinlə birlikdə müəyyən edilir'] },
] as const;
const FAQ = [
  ['Şirkət işçilərin sağlamlıq məlumatlarını görəcəkmi?', 'Xeyr. Şirkət yalnız aktivləşdirilmiş kodların ümumi sayını görür. Kimin qoşulduğu, menstrual dövr, hamiləlik və ya digər sağlamlıq qeydləri işəgötürənə heç vaxt açılmır.'],
  ['İşçi şirkətdən ayrılarsa, nə baş verir?', 'Abunəlik şirkətə bağlıdır və müqavilə şərtlərinə uyğun olaraq başqa işçiyə verilə bilər. İşçinin öz qeydləri onun şəxsi hesabında qalır.'],
  ['Qiymət necə müəyyən edilir?', 'Qiymət işçi sayına, seçilən paketə və müddətə görə fərdi hazırlanır. Formu doldurun, 2 iş günü ərzində təklifimizi göndərək.'],
  ['Anacan həkimi əvəz edirmi?', 'Xeyr. Anacan ümumi məlumat və izləmə vasitələri təqdim edir, diaqnoz qoymur və müalicə təyin etmir. Təcili əlamətlərdə tətbiq həmişə həkimə və ya 103 nömrəsinə yönləndirir.'],
  ['Yalnız qadın işçilər qoşula bilər?', 'Xeyr. Atalar da tətbiqə qoşularaq həyat yoldaşı ilə birlikdə prosesi izləyə bilər. Kimin qoşulacağına şirkət özü qərar verir.'],
] as const;
const SIZES = ['1–49', '50–249', '250–999', '1000 və daha çox'] as const;

function Photo({ name, alt, width, height, eager = false }: { name: string; alt: string; width: number; height: number; eager?: boolean }) {
  return <img src={`${IMG}${name}.webp`} alt={alt} width={width} height={height} loading={eager ? 'eager' : 'lazy'} decoding="async"/>;
}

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
    setStatus('E-poçt proqramınız açıldı. Məktubu göndərin, 2 iş günü ərzində cavab verəcəyik.');
  };
  return <div className="biz">
    <section className="biz-hero">
      <div className="biz-hero-text">
        <Eyebrow>Anacan iş yerində</Eyebrow>
        <h1>Analıq yolunda <em>işçilərinizin yanında olun.</em></h1>
        <p>Anacan Premium-u işçilərinizə sosial paketin bir hissəsi kimi təqdim edin. Menstrual dövr, hamiləlik, analıq məzuniyyəti və körpənin ilk ili üçün Azərbaycan dilində etibarlı köməkçi. Xərci şirkət ödəyir, sağlamlıq məlumatları isə yalnız işçinin özündə qalır.</p>
        <div className="biz-actions"><a className="biz-primary" href="#teklif">Təklif alın<Arrow/></a><a className="biz-secondary" href="#nece-isleyir">Necə işləyir</a></div>
      </div>
      <figure className="biz-hero-media">
        <Photo name="hero" alt="Ofisdə telefonuna baxan hamilə qadın" width={1200} height={896} eager/>
        <figcaption className="biz-float"><ShieldCheck size={18} strokeWidth={1.8} aria-hidden="true"/><span><b>Tam məxfilik</b>Şirkət heç bir sağlamlıq məlumatı görmür</span></figcaption>
      </figure>
    </section>

    <ul className="biz-trust" aria-label="Əsas üstünlüklər">
      <li><Users size={20} strokeWidth={1.6} aria-hidden="true"/><span><b>İşçi üçün ödənişsiz</b>Xərci şirkət qarşılayır</span></li>
      <li><Lock size={20} strokeWidth={1.6} aria-hidden="true"/><span><b>Məxfi</b>Hesabatlarda yalnız ümumi say</span></li>
      <li><MessagesSquare size={20} strokeWidth={1.6} aria-hidden="true"/><span><b>Ana dilində</b>Azərbaycan dilində məzmun</span></li>
    </ul>

    <section className="site-section">
      <div className="biz-heading"><Eyebrow>Kimə kömək edir</Eyebrow><h2>Hər həyat mərhələsi üçün bir tətbiq</h2><p>Bir işçi ailə qurmağı planlaşdırır, digəri analıq məzuniyyətindən qayıdır. Anacan hər ikisinin yanındadır.</p></div>
      <div className="biz-stages">{STAGES.map(item => <a className="biz-stage" key={item.kind} href={href(item.kind)}>
        <Photo name={item.img} alt={item.title} width={640} height={794}/>
        <div><h3>{item.title}</h3><p>{item.text}</p><span className="biz-more">Ətraflı<Arrow diagonal/></span></div></a>)}</div>
    </section>

    <section className="site-section biz-split">
      <figure className="biz-split-media"><Photo name="return" alt="Analıq məzuniyyətindən sonra işə qayıdan ana iş yoldaşı ilə görüşür" width={1264} height={848}/></figure>
      <div>
        <Eyebrow>İnsan resursları üçün</Eyebrow><h2>Niyə şirkətlər Anacan-ı seçir</h2>
        <ol className="biz-reasons">{REASONS.map(([title, text]) => <li key={title}><h3>{title}</h3><p>{text}</p></li>)}</ol>
      </div>
    </section>

    <section className="site-section" id="nece-isleyir">
      <div className="biz-heading"><Eyebrow>Proses</Eyebrow><h2>Necə işləyir</h2><p>Başlamaq üçün bir görüş kifayətdir.</p></div>
      <ol className="biz-steps">{STEPS.map(([title, text]) => <li key={title}><h3>{title}</h3><p>{text}</p></li>)}</ol>
    </section>

    <section className="site-section biz-privacy">
      <div className="biz-privacy-text">
        <ShieldCheck size={30} strokeWidth={1.5} aria-hidden="true"/>
        <h2>Sağlamlıq məlumatı işçiyə məxsusdur, şirkətə deyil.</h2>
        <p>Xərci siz ödəyirsiniz, lakin işçinin menstrual dövr, hamiləlik və ya körpə ilə bağlı qeydlərini heç kim, o cümlədən işəgötürən görmür.</p>
        <ul>{['Hesabatlarda ad yoxdur, yalnız aktivləşmə sayı', 'Məlumatlar heç vaxt satılmır', 'Reklam məqsədilə istifadə olunmur'].map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul>
        <a className="biz-link" href={href('privacy')}>Məxfilik siyasəti<Arrow diagonal/></a>
      </div>
      <figure><Photo name="privacy" alt="Telefonu əlində tutan qadın" width={1000} height={747}/></figure>
    </section>

    <section className="site-section">
      <div className="biz-heading"><Eyebrow>Paketlər</Eyebrow><h2>Komandanıza uyğun seçim</h2><p>Qiymət işçi sayına və müddətə görə fərdi hazırlanır.</p></div>
      <div className="biz-packages">{PACKAGES.map(item => <article className={`biz-package${'highlight' in item ? ' on' : ''}`} key={item.name}>
        {'highlight' in item && <span className="biz-badge">Ən çox seçilən</span>}
        <p className="biz-who">{item.who}</p><h3>{item.name}</h3><ul>{item.items.map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul>
        <p className="biz-price">Qiymət sorğu əsasında</p><a className={'highlight' in item ? 'biz-primary' : 'biz-secondary'} href="#teklif">Təklif alın<Arrow/></a></article>)}</div>
    </section>

    <section className="site-section biz-form-wrap" id="teklif">
      <div className="biz-form-intro"><Eyebrow>Əlaqə</Eyebrow><h2>Şirkətiniz üçün təklif alın</h2>
        <p>Formu doldurun. 2 iş günü ərzində sizə fərdi təklif göndərəcək və ya qısa görüş təyin edəcəyik.</p>
        <ul>{['Öhdəliksiz ilkin görüş', 'Komandanıza uyğun fərdi qiymət', 'Başlamaq üçün texniki iş tələb olunmur'].map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul>
        <p className="biz-direct">Birbaşa yazın: <a href="mailto:info@anacan.az">info@anacan.az</a></p></div>
      <form className="biz-form" onSubmit={send}>
        <div className="biz-row"><div><label htmlFor="biz-company">Şirkətin adı</label><input id="biz-company" name="company" autoComplete="organization" maxLength={120} required/></div>
          <div><label htmlFor="biz-size">İşçi sayı</label><select id="biz-size" name="size" required defaultValue=""><option value="" disabled>Seçin</option>{SIZES.map(size => <option key={size}>{size}</option>)}</select></div></div>
        <div className="biz-row"><div><label htmlFor="biz-name">Ad, soyad</label><input id="biz-name" name="name" autoComplete="name" maxLength={100} required/></div>
          <div><label htmlFor="biz-role">Vəzifə</label><input id="biz-role" name="role" autoComplete="organization-title" maxLength={100}/></div></div>
        <div className="biz-row"><div><label htmlFor="biz-email">İş e-poçtu</label><input id="biz-email" name="email" type="email" autoComplete="email" maxLength={254} required/></div>
          <div><label htmlFor="biz-phone">Telefon</label><input id="biz-phone" name="phone" type="tel" autoComplete="tel" maxLength={30}/></div></div>
        <label htmlFor="biz-message">Qeyd (istəyə bağlı)</label><textarea id="biz-message" name="message" rows={4} maxLength={2000}/>
        <button type="submit" className="biz-primary">Təklif alın<Arrow diagonal/></button>
        <p className="biz-help">Düymə e-poçt proqramınızı hazır məktubla açır. Sayt heç bir məlumatı saxlamır.</p><p role="status" className="biz-help">{status}</p>
      </form>
    </section>

    <section className="site-section biz-faq">
      <div className="biz-heading"><Eyebrow>Suallar</Eyebrow><h2>Tez-tez verilən suallar</h2></div>
      <div className="site-faq-list">{FAQ.map(([question, answer]) => <details key={question}><summary>{question}<span aria-hidden="true">+</span></summary><p>{answer}</p></details>)}</div>
    </section>
  </div>;
}
