import type { WebsiteBoot } from './model';
import { WebsiteContext } from './context';
import { LanguageLinks, WebsiteFooter, WebsiteHeader } from './components';
import Home from './Home';
import Journal, { ArticlePage } from './Journal';
import CalculatorPage from './CalculatorPages';
import { ContactPage, DownloadPage, EditorialPage, FaqPage, FeaturesPage, LegalPage, NotFoundPage, SimulatorPage, SymptomsPage, ToolsPage } from './Pages';
import DetailPageView from './DetailPage';
import {DETAIL_PAGES,type DetailPage,isShopPage,isCalcPage,sitePath} from './routes';
import { rememberDownloadSource } from './store-links';
import CalcPageView from './CalcPages';
import ShopPage from './Shop';
import BusinessPage from './Business';
import BusinessAskPage from './BusinessAsk';
import { NewsArticlePage, NewsListPage } from './News';
import { isToolPage } from './tools/tool-routes';
import ToolPageView from './tools/ToolPages';

export default function Website({boot}:{boot:WebsiteBoot}) {
  const page=boot.route.kind;
  // Remembers which page and section sent the visitor to the download page, so its store links can name it as the campaign.
  const remember=(event:React.MouseEvent<HTMLDivElement>)=>{
    const link=(event.target as Element).closest?.('a'); if(!link) return;
    let path=''; try { path=new URL(link.href, location.href).pathname; } catch { return; }
    if(!path.endsWith(sitePath(boot.route.language,'download'))) return;
    const section=link.closest('header')?'header':link.closest('footer')?'footer':link.closest('.site-download-card')?'card':link.closest('.tl-app')?'tool':'link';
    rememberDownloadSource(`${page}_${section}`);
  };
  return <WebsiteContext.Provider value={boot}><div onClickCapture={remember} className="anacan-website" lang={boot.route.language} dir={boot.route.language==='ar'?'rtl':'ltr'}><WebsiteHeader/><main id="main" className={`site-main site-page-${page}`}>
    {(DETAIL_PAGES as readonly string[]).includes(page)?<DetailPageView kind={page as DetailPage}/>:isShopPage(page)?<ShopPage kind={page}/>:page==='business'?<BusinessPage/>:page==='businessAsk'?<BusinessAskPage/>:isToolPage(page)?<ToolPageView kind={page}/>:isCalcPage(page)?<CalcPageView kind={page}/>:page==='news'?<NewsListPage/>:page==='newsArticle'?<NewsArticlePage/>:page==='home'?<Home/>:page==='journal'?<Journal/>:page==='article'?<ArticlePage/>:page==='ovulation'||page==='dueDate'?<CalculatorPage kind={page}/>:page==='tools'?<ToolsPage/>:page==='features'?<FeaturesPage/>:page==='faq'?<FaqPage/>:page==='editorial'?<EditorialPage/>:page==='contact'?<ContactPage/>:page==='download'?<DownloadPage/>:page==='privacy'||page==='terms'?<LegalPage kind={page}/>:page==='symptoms'?<SymptomsPage/>:page==='simulator'?<SimulatorPage/>:<NotFoundPage/>}
    <LanguageLinks/>
  </main><WebsiteFooter/></div></WebsiteContext.Provider>;
}
