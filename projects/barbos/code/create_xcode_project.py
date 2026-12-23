from pathlib import Path
import hashlib
root = Path(__file__).resolve().parent

def ident(name):
    return hashlib.sha256(name.encode()).hexdigest()[:24].upper()

def q(text):
    return '"' + text.replace('\\', '\\\\').replace('"', '\\"') + '"'

objects = []
def obj(name, value):
    objects.append(f'{ident(name)} = {{ {value} }};')
    return ident(name)

files = ['Barbos.swift'] + [f'Sources/{x.name}' for x in sorted((root/'Sources').glob('*.swift'))]
refs=[]; builds=[]
for file in files:
    refs.append(obj('ref:'+file, f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {q(file)}; sourceTree = "<group>";'))
    builds.append(obj('build:'+file, f'isa = PBXBuildFile; fileRef = {ident("ref:"+file)};'))
product = obj('product', 'isa = PBXFileReference; explicitFileType = wrapper.application; path = Barbos.app; sourceTree = BUILT_PRODUCTS_DIR;')
products = obj('products', f'isa = PBXGroup; children = ({product},{ident("widgetproduct")},); name = Products; sourceTree = "<group>";')
main = obj('main', f'isa = PBXGroup; children = ({",".join(refs+[products])},{ident("widgetref")},); sourceTree = "<group>";')
sources = obj('sources', f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({",".join(builds)},); runOnlyForDeploymentPostprocessing = 0;')
frameworks = obj('frameworks', 'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
resources = obj('resources', 'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
base = '''CLANG_ENABLE_MODULES = YES; SWIFT_VERSION = 5.0; IPHONEOS_DEPLOYMENT_TARGET = 17.0; SDKROOT = iphoneos;'''
target = '''PRODUCT_NAME = Barbos; PRODUCT_BUNDLE_IDENTIFIER = local.ars.barbos.ios; GENERATE_INFOPLIST_FILE = YES; INFOPLIST_FILE = iOS-Info.plist; MARKETING_VERSION = 0.8.0; CURRENT_PROJECT_VERSION = 8; CODE_SIGN_STYLE = Automatic; TARGETED_DEVICE_FAMILY = "1,2"; SUPPORTED_PLATFORMS = "iphoneos iphonesimulator"; INFOPLIST_KEY_CFBundleDisplayName = "Барбос"; INFOPLIST_KEY_NSMicrophoneUsageDescription = "Голосовые поручения Барбосу по нажатию кнопки"; INFOPLIST_KEY_NSSpeechRecognitionUsageDescription = "Распознавание речи на русском и английском"; INFOPLIST_KEY_NSRemindersFullAccessUsageDescription = "Создание и чтение задач по поручению пользователя"; INFOPLIST_KEY_NSCalendarsFullAccessUsageDescription = "Управление событиями по поручению пользователя"; INFOPLIST_KEY_UILaunchScreen_Generation = YES;'''
for prefix, settings in [('project',base), ('target',base+target)]:
    configs=[]
    for mode in ['Debug','Release']:
        conf=settings+(' SWIFT_OPTIMIZATION_LEVEL = "-Onone";' if mode=='Debug' else ' SWIFT_OPTIMIZATION_LEVEL = "-O";')
        configs.append(obj(prefix+mode, f'isa = XCBuildConfiguration; buildSettings = {{ {conf} }}; name = {mode};'))
    obj(prefix+'configs', f'isa = XCConfigurationList; buildConfigurations = ({",".join(configs)},); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
obj('widgetref', 'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = Widget/BarbosWidget.swift; sourceTree = "<group>";')
obj('widgetbuild', f'isa = PBXBuildFile; fileRef = {ident("widgetref")};')
obj('widgetproduct', 'isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; path = BarbosWidget.appex; sourceTree = BUILT_PRODUCTS_DIR;')
obj('widgetsources', f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({ident("widgetbuild")},); runOnlyForDeploymentPostprocessing = 0;')
widgetConfigs=[]
for mode in ['Debug','Release']:
    settings = base + ' PRODUCT_NAME = BarbosWidget; PRODUCT_BUNDLE_IDENTIFIER = local.ars.barbos.ios.widget; GENERATE_INFOPLIST_FILE = YES; INFOPLIST_FILE = Widget/Info.plist; MARKETING_VERSION = 0.8.0; CURRENT_PROJECT_VERSION = 8; CODE_SIGN_STYLE = Automatic; TARGETED_DEVICE_FAMILY = "1,2"; SKIP_INSTALL = YES; APPLICATION_EXTENSION_API_ONLY = YES;'
    widgetConfigs.append(obj('widget'+mode, f'isa = XCBuildConfiguration; buildSettings = {{ {settings} }}; name = {mode};'))
obj('widgetconfigs', f'isa = XCConfigurationList; buildConfigurations = ({",".join(widgetConfigs)},); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
obj('widgettarget', f'isa = PBXNativeTarget; buildConfigurationList = {ident("widgetconfigs")}; buildPhases = ({ident("widgetsources")},); buildRules = (); dependencies = (); name = BarbosWidget; productName = BarbosWidget; productReference = {ident("widgetproduct")}; productType = "com.apple.product-type.app-extension";')
obj('widgetproxy', f'isa = PBXContainerItemProxy; containerPortal = {ident("project")}; proxyType = 1; remoteGlobalIDString = {ident("widgettarget")}; remoteInfo = BarbosWidget;')
obj('widgetdependency', f'isa = PBXTargetDependency; target = {ident("widgettarget")}; targetProxy = {ident("widgetproxy")};')
obj('widgetembedfile', f'isa = PBXBuildFile; fileRef = {ident("widgetproduct")}; settings = {{ ATTRIBUTES = (RemoveHeadersOnCopy,); }};')
obj('widgetembed', f'isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = ({ident("widgetembedfile")},); name = "Embed App Extensions"; runOnlyForDeploymentPostprocessing = 0;')
obj('target', f'isa = PBXNativeTarget; buildConfigurationList = {ident("targetconfigs")}; buildPhases = ({sources},{frameworks},{resources},{ident("widgetembed")},); buildRules = (); dependencies = ({ident("widgetdependency")},); name = Barbos; productName = Barbos; productReference = {product}; productType = "com.apple.product-type.application";')
obj('project', f'isa = PBXProject; attributes = {{ LastUpgradeCheck = 1600; }}; buildConfigurationList = {ident("projectconfigs")}; compatibilityVersion = "Xcode 14.0"; developmentRegion = ru; hasScannedForEncodings = 0; knownRegions = (ru,en,Base,); mainGroup = {main}; productRefGroup = {products}; projectDirPath = ""; projectRoot = ""; targets = ({ident("target")},{ident("widgettarget")},);')
project = '// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n' + '\n'.join(objects) + f'\n}}; rootObject = {ident("project")}; }}\n'
(root/'Barbos.xcodeproj/project.pbxproj').write_text(project)
