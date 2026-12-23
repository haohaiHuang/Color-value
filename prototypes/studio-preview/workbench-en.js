// UI labels only. Artwork, colour data and exported layer keys keep their source values.
const studioEnglish = {
 '拾色 Studio · 配色工作台':'ColorValue Studio',
 '拾色':'ColorValue', '切换到拾色':'Switch to ColorValue', '无法打开拾色，请重试':'Couldn’t open the picker. Try again.',
 '设置':'Settings', '撤销':'Undo', '撤销上次修改 ⌘Z':'Undo last change ⌘Z', '导出 PNG':'Export PNG', '复制 CSS':'Copy CSS',
 '颜色来源':'Color source', '重新提取或整套配色':'Resample or recolor the design', '更多配色操作':'More color actions',
 '换参考图':'Reference', '屏幕取色':'Pick color', '在参考图取色，点取或拖到作品':'Pick a color from the reference or drag it onto the design',
 '重新提取五色':'Resample five colors', '用五色重配整幅作品':'Apply all five colors to the design',
 '最近取色':'Recent colors', '展开最近取色':'Show recent colors', '收起最近取色':'Collapse recent colors',
 '展开最近取色，最多 48 个':'Show up to 48 recent colors', '我的收藏':'Favorites', '我的色板':'Palettes',
 '保存当前五色':'Save these five colors', '当前没有完整的五色':'Select five colors first.',
 '已保存到我的色板':'Palette saved', '未能保存色板':'Couldn’t save the palette.',
 '编辑收藏':'Edit favorites', '编辑':'Edit', '完成':'Done', '完成编辑':'Finish editing',
 '点右侧星标收藏颜色':'Use the star on the right to save a color.',
 '未能取消收藏':'Couldn’t remove the favorite.', '已移除色板':'Palette removed', '未能移除色板':'Couldn’t remove the palette.',
 '点 + 保存当前五色':'Click + to save these five colors.', '收藏当前颜色':'Add to favorites', '取消收藏':'Remove from favorites',
 '未能记录颜色':'Couldn’t save the color.', '未能更新收藏':'Couldn’t update favorites.',
 '作品预览':'Design preview', '切换作品':'Choose design', '自定义':'Custom',
 '按住对比':'Compare', '按住查看原稿':'Hold to see the original', '放大点选':'Zoom in to select', '退出放大':'Exit zoom',
 '点选对象后返回工作台':'Select an object to return', '作品用色':'Colors', '收起':'Collapse',
 '所选颜色调整':'Adjust selected color', '编辑当前 HEX':'Edit HEX value', '复制 HEX':'Copy HEX', '复制当前 HEX':'Copy current HEX value',
 '明度':'Lightness', '色相':'Hue', '饱和度':'Saturation',
 '对比度':'Contrast', '目标':'Target', '对比度目标':'Contrast target', '当前':'Now', '建议':'Fix',
 '正文 AA · 4.5∶1':'Body AA · 4.5∶1', '正文 AAA · 7∶1':'Body AAA · 7∶1', '大字 AA · 3∶1':'Large AA · 3∶1',
 '正文 AA ·':'Body AA ·', '正文 AAA ·':'Body AAA ·', '大字 AA ·':'Large AA ·', '大字 AA':'Large AA',
 '调整范围':'Adjust colors', '只改字色':'Text only', '只改底色':'Background only', '字色和底色':'Both colors',
 '悬停预览':'Preview', '按住预览':'Hold to preview', '预览中':'Previewing', '采用建议':'Apply fix',
 '已达标':'Pass', '未达标':'Fail', '无法确定这段文字的底色。':'The background for this text is unknown.',
 '选择文字，查看它和底色的对比度。':'Select text to check its contrast against the background.',
 '请输入三位或六位 HEX 色值':'Enter a 3- or 6-digit HEX value.', '这部分保留了原图像素':'This area uses the original image.',
 '已更换参考图，作品配色已保留':'Reference updated. Your design colors are unchanged.',
 '请换一张有可见颜色的图片':'Choose an image with visible colors.', '已重新取色，作品配色已保留':'Colors resampled. Your design is unchanged.',
 '已按明暗替换整幅用色，可撤销':'Recolored by lightness. Use Undo to revert.',
 '屏幕取色不可用':'Screen sampling is unavailable.', '松手应用，移出画面或按 Esc 取消':'Release to apply. Drag away or press Esc to cancel.',
 '无法复制，请重试':'Couldn’t copy. Try again.', '无法生成预览图':'Couldn’t create a preview.',
 '导入截图':'Import Screenshot', '导入截图生成试色稿':'Import a screenshot as an editable design',
 '如需导入截图，请在设置里添加并启用重建服务':'Add and enable a service in Settings to import screenshots.',
 '离线模式仅支持在左栏导入图片取色':'Offline, use the reference image to sample colors.',
 '关闭设置':'Close settings', '本机代理':'Local agents', '云端服务':'Cloud services',
 '名称':'Name', '工作室':'Studio', '接口地址':'Endpoint URL', '视觉模型 ID':'Vision model ID',
 '填写服务商提供的模型名称':'Model name from your provider', 'API 密钥':'API key',
 '支持兼容 OpenAI Chat Completions 的图像接口。保存时不会发送请求。':'Use a vision endpoint compatible with OpenAI Chat Completions. Saving sends no requests.',
 '取消':'Cancel', '保存':'Save', '从截图生成试色稿':'Create a design from a screenshot', '待发送的截图':'Screenshot to send',
 '选择重建服务':'Choose a service', '确认后，截图只会发送给选中的服务，可能产生费用。请避开敏感内容。':'Only the selected service will receive this screenshot after you confirm. Charges may apply. Avoid sensitive content.',
 '发送并生成':'Send and generate', '生成中…':'Generating…',
 '请选择 12 MB 以内的 PNG、JPEG 或 WebP 截图':'Choose a PNG, JPEG or WebP screenshot up to 12 MB.',
 '未能生成试色稿。请检查服务或换一张截图。':'Couldn’t create the design. Check the service or try another screenshot.',
 '已生成试色稿，按住对比可查看原图':'Design ready. Hold Compare to see the original.',
 '未能导入。请检查本机服务后再试。':'Import failed. Check the local service and try again.',
 '换参考图 · 仅在本机取色':'Change reference · Colors are sampled on this Mac',
 '导入截图 · 选择服务并确认后发送':'Import screenshot · Choose a service and confirm before sending',
 '未能生成可编辑的样稿。请检查模型连接或改试清晰的界面截图。':'Couldn’t create an editable design. Check the model connection or try a clearer screenshot.',
 '请选择小于 12 MB 的图片。':'Choose an image under 12 MB.', '请先缩小到 2400 万像素以内。':'Resize the image to 24 megapixels or less.',
 '未找到所选本机服务。':'The selected local service was not found.'
}
const studioLayers = {
 '笔记应用':'Notes', '纸张':'Paper', '笔记侧栏':'Sidebar', '栏间分隔':'Divider', '返回':'Back', '新建笔记':'New note',
 '编辑工具':'Edit tools', '分享图标':'Share', '更多图标':'More', '文件夹名':'Folder', '笔记数量':'Note count',
 '搜索框':'Search field', '搜索图标':'Search icon', '搜索提示':'Search hint', '分组标题':'Group title',
 '卡片背景':'Card', '卡片标题':'Title', '卡片摘要':'Brief', '卡片时间':'Time', '置顶图标':'Pin', '笔记分隔线':'Note divider',
 '文字格式':'Formatting', '清单与附件':'Attachments', '文章日期':'Date', '笔记标题':'Heading', '拍摄说明':'Description',
 '图注':'Caption', '清单标题':'List title', '清单进度':'List progress', '完成标记':'Done', '对勾':'Check', '清单项':'List item',
 '完成划线':'Strike', '待办标记':'To-do',
 '音乐播放器':'Music', '播放器背景':'Player', '声波标记':'Waveform', '唱片栏目':'Records', '曲目编号':'Track no.',
 '黑胶唱片':'Vinyl', '唱片标签':'Label', '标签描边':'Label edge', '唱片轴孔':'Spindle', '唱片封套':'Sleeve',
 '专辑名称':'Album', '唱片版号':'Edition', '落日':'Sun', '远丘':'Hills', '暗红山谷':'Valley', '山影':'Shadows',
 '封套曲线':'Curve', '歌曲标题':'Song', '歌手名称':'Artist', '收藏爱心':'Heart', '进度底轨':'Track',
 '已播放进度':'Progress', '进度滑块':'Thumb', '已播放时间':'Elapsed', '歌曲时长':'Duration', '上一曲':'Previous',
 '播放按钮':'Play', '播放图标':'Play icon', '下一曲':'Next',
 '文件同步':'File sync', '窗口底色':'Window', '顶栏':'Top bar', '云盘图标':'Cloud', '云盘箭头':'Arrow',
 '工作区':'Workspace', '切换工作区':'Switcher', '文件导航':'Files', '传输导航':'Transfers', '共享导航':'Shared',
 '当前栏目':'Section', '账户头像':'Avatar', '用户图标':'User', '传输标题':'Transfer title', '传输概要':'Summary',
 '暂停按钮':'Pause', '暂停标记':'Pause icon', '暂停文字':'Pause text', '表头背景':'Header', '表头':'Heading',
 '行分隔线':'Divider', '视频图标底':'Video tile', '视频图标':'Video', '文件名称':'File name', '文件路径':'Path',
 '文件大小':'File size', '上传进度':'Upload', '剩余时间':'Time left', '进度条':'Progress', '暂停或取消':'Controls',
 '异常行':'Error row', '文档图标底':'Doc tile', '文档图标':'Document', '文档内容':'Content', '警告标记':'Warning',
 '感叹号':'Alert', '异常状态':'Error', '失败原因':'Reason', '重试按钮':'Retry', '重试图标':'Retry icon',
 '重试文字':'Label', '图片图标底':'Image tile', '图片图标':'Image', '图片太阳':'Sun icon',
 '音频图标底':'Audio tile', '音频图标':'Audio', '已完成标记':'Check', '完成状态':'Status', '完成时间':'Finished',
 '打开文件夹':'Folder', '上传统计':'Uploads', '清除记录':'Clear',
 '数据看板':'Dashboard', '看板背景':'Canvas', '看板标题':'Heading', '销售渠道':'Channel', '切换渠道':'Switcher',
 '日期底色':'Date field', '选择日期':'Calendar', '统计周期':'Period', '指标分隔':'Divider', '指标名称':'Metric',
 '实付金额':'Sales', '支付订单':'Orders', '客单价':'Avg. order', '上周金额':'Last sales', '上周订单':'Last orders',
 '上周客单价':'Last avg.', '金额增幅':'Growth', '订单增幅':'Orders Δ', '客单增幅':'Avg. Δ',
 '图表标题':'Chart title', '本周日期':'This week', '上周日期':'Last week', '金额网格':'Grid', '金额刻度':'Scale',
 '上周实付':'Last week', '本周实付':'This week', '星期':'Day', '周末摘要底':'Summary', '趋势标记':'Trend', '周末摘要':'Weekend',
 '建筑手记':'Architecture', '刊名':'Masthead', '英文刊名':'Subtitle', '栏目':'Section', '页眉分隔线':'Header rule',
 '期号':'Issue', '文章标题':'Title', '项目原名':'Project', '资料分隔线':'Divider', '建筑师标签':'Byline',
 '建筑师':'Architect', '地点标签':'Location label', '地点':'Location', '年份标签':'Year label', '建成年份':'Year',
 '资料细线':'Rule', '段落标题':'Heading', '正文':'Body', '页码':'Page',
 '柑橘市集':'Citrus', '海报纸张':'Paper', '季节标语':'Tagline', '市集期数':'Edition', '海报横线':'Rule',
 '市集标题':'Title', '开市日期':'Date', '开市时间':'Time', '果实投影':'Shadow', '右上叶片':'Top leaf', '叶片':'Leaf',
 '叶脉':'Vein', '果梗':'Stem', '橘皮':'Peel', '背光面':'Shade', '果蒂':'Calyx', '垂叶':'Lower leaf', '垂叶纹':'Veins',
 '橘皮斑点':'Spots', '左下叶片':'Base leaf', '切面外皮':'Rind', '切面白瓤':'Pith', '果肉':'Pulp', '果瓣纤维':'Fibers',
 '橘花':'Blossom', '花蕊':'Stamen', '地址':'Address', '入场说明':'Entry'
}

function studioLayer(text){
 const match=text.match(/^([^ ·]+)(.*)$/)
 return match && Object.hasOwn(studioLayers,match[1]) ? studioLayers[match[1]]+match[2] : text
}

const studioPhrases=[text=>{
 let m
 if((m=text.match(/^另 (\d+) 项$/)))return m[1]+' more'
 if((m=text.match(/^同时修改 (\d+) 处(.+)$/)))return 'Edit all '+m[1]+' matching layers'
 if((m=text.match(/^「(.+)」字色$/)))return 'Text color: “'+m[1]+'”'
 if((m=text.match(/^固定(底色|字色)无法达到 (.+)∶1。可改选「字色和底色」。$/)))
  return 'A fixed '+(m[1]==='字色'?'text':'background')+' color can’t reach '+m[2]+':1. Choose Both colors.'
 if((m=text.match(/^「(.+)」将不达标$/)))return studioLayer(m[1])+' would fail'
 if((m=text.match(/^另有 (\d+) 处文字将不达标$/)))return m[1]+' other text layers would fail'
 if((m=text.match(/^复制 (.+) 的 HEX(.*)$/)))return 'Copy HEX for '+studioLayer(m[1])+m[2]
 if((m=text.match(/^已复制当前作品的 (\d+) 个 CSS 变量$/)))return 'Copied '+m[1]+' CSS variables'
 if((m=text.match(/^已复制 (.+)$/)))return 'Copied '+studioLayer(m[1])
 if((m=text.match(/^已应用并复制 (.+)$/)))return 'Applied and copied '+m[1]
 if((m=text.match(/^已生成 (.+) PNG$/)))return 'Saved '+m[1]+' PNG'
 if((m=text.match(/^(#[\dA-F]+) · 点选或拖入画面$/i)))return m[1]+' · Select or drag onto the design'
 if((m=text.match(/^(取消收藏|已取消收藏|复制) (#[\dA-F]+)$/i)))return ({取消收藏:'Unfavorite',已取消收藏:'Removed from favorites:',复制:'Copy'})[m[1]]+' '+m[2]
 if((m=text.match(/^移除色板「(.+)」(？?)$/)))return 'Remove palette “'+m[1]+'”'+(m[2]?'?':'')
 if((m=text.match(/^自定义 · (\d+)$/)))return 'Custom · '+m[1]
 if((m=text.match(/^正在重建图层 · (\d+) 秒$/)))return 'Rebuilding layers · '+m[1]+'s'
 if((m=text.match(/^通过 (.+) 调用 (.+)，截图可能发送到模型服务端$/)))return m[1]+' will use '+m[2]+'. The screenshot may be sent to the model provider.'
 if(text.startsWith('预览　'))return 'Preview　'+text.slice(3).split('　').map(studioLayer).join('　')
}]
