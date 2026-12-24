-- Development tips (mommy home hero) for 12–23 months ('toddler') and 24+ months ('preschool').
-- Until now every child from 6 months on got the 'older' tips (first foods, crawling and sitting), also at 14 months.
-- The app maps ages with developmentAgeGroup() in app/lib/features/home_mommy/widgets/development_tips_widget.dart.
-- Wording follows CDC "Learn the Signs. Act Early." milestones (12, 15, 18, 24 months) and WHO guidance that children
-- eat family foods from about 12 months; general play and care ideas only, no medical claims.
-- [VERIFY] medical review of the texts before applying. Languages without a column fall back (row_translation.dart):
-- kk/uz/ka/ky/tk -> ru, others -> en.
-- Idempotent: skips rows whose (age_group, sort_order) already exist.

insert into public.development_tips
  (age_group, sort_order, emoji, is_active, title, content, title_az, content_az, title_en, content_en, title_ru, content_ru, title_tr, content_tr)
select v.* from (values
  ('toddler', 1, '🚶', true,
   'First Steps', 'Give safe space to practise walking, holding furniture or your hand',
   'İlk addımlar', 'Mebelə və ya əlinizdən tutaraq yeriməyi məşq etməsi üçün təhlükəsiz yer ayırın',
   'First Steps', 'Give safe space to practise walking, holding furniture or your hand',
   'Первые шаги', 'Дайте безопасное место, чтобы малыш учился ходить, держась за мебель или вашу руку',
   'İlk Adımlar', 'Mobilyaya ya da elinize tutunarak yürümeyi deneyebileceği güvenli bir alan açın'),
  ('toddler', 2, '🥄', true,
   'Family Meals', 'Offer soft, small pieces of family food and let your child try to feed themselves',
   'Ailə süfrəsi', 'Ailə yeməyindən yumşaq, xırda doğranmış tikələr verin, özü yeməyə çalışsın',
   'Family Meals', 'Offer soft, small pieces of family food and let your child try to feed themselves',
   'Общий стол', 'Предлагайте мягкие мелкие кусочки еды с общего стола, пусть малыш пробует есть сам',
   'Aile Sofrası', 'Aile yemeğinden yumuşak, küçük parçalar verin, kendi kendine yemeyi denesin'),
  ('toddler', 3, '🗣️', true,
   'First Words', 'Name what you see together and answer every sound and word your child says',
   'İlk sözlər', 'Birlikdə gördüklərinizi adlandırın, dediyi hər səsə və sözə cavab verin',
   'First Words', 'Name what you see together and answer every sound and word your child says',
   'Первые слова', 'Называйте всё, что видите вместе, и отвечайте на каждый звук и слово малыша',
   'İlk Kelimeler', 'Birlikte gördüklerinizin adını söyleyin, çıkardığı her sese ve kelimeye karşılık verin'),
  ('preschool', 1, '⚽', true,
   'Active Play', 'Make time every day for running, jumping and kicking a ball',
   'Aktiv oyun', 'Hər gün qaçmaq, tullanmaq və top vurmaq üçün vaxt ayırın',
   'Active Play', 'Make time every day for running, jumping and kicking a ball',
   'Активные игры', 'Каждый день находите время побегать, попрыгать и попинать мяч',
   'Hareketli Oyun', 'Her gün koşmaya, zıplamaya ve top tekmelemeye zaman ayırın'),
  ('preschool', 2, '🧺', true,
   'Little Helper', 'Let your child help with simple tasks, like putting toys away',
   'Kiçik köməkçi', 'Oyuncaqları yığmaq kimi sadə işlərdə kömək etməsinə imkan verin',
   'Little Helper', 'Let your child help with simple tasks, like putting toys away',
   'Маленький помощник', 'Позволяйте помогать в простых делах, например убирать игрушки',
   'Küçük Yardımcı', 'Oyuncakları toplamak gibi basit işlerde yardım etmesine izin verin'),
  ('preschool', 3, '📚', true,
   'Talking Books', 'While reading, ask about the pictures and give your child time to answer',
   'Danışan kitablar', 'Kitab oxuyarkən şəkillər haqqında soruşun və cavab verməsinə vaxt verin',
   'Talking Books', 'While reading, ask about the pictures and give your child time to answer',
   'Книжки-разговоры', 'Читая, спрашивайте о картинках и давайте время ответить',
   'Konuşan Kitaplar', 'Kitap okurken resimler hakkında sorun ve cevap vermesi için zaman tanıyın')
) as v(age_group, sort_order, emoji, is_active, title, content, title_az, content_az, title_en, content_en, title_ru, content_ru, title_tr, content_tr)
where not exists (
  select 1 from public.development_tips d where d.age_group = v.age_group and d.sort_order = v.sort_order
);
