#include <KIO/WorkerBase>
#include <KIO/UDSEntry>
#include <QCoreApplication>
#include <QFile>
#include <QFileInfo>
#include <QDateTime>
#include <QJsonDocument>
#include <QJsonObject>
#include <QDir>
#include <QMimeDatabase>
#include <sys/stat.h>
class FilesRecent : public KIO::WorkerBase {
 QString cache=QDir::homePath()+"/.cache/files/";
 QJsonObject entries(){QFile f(cache+"recents-links.json");if(!f.open(QIODevice::ReadOnly))return {};return QJsonDocument::fromJson(f.readAll()).object();}
 bool resolve(const QString&name,const QJsonObject&data,QString&target){
  if(name.isEmpty()||name=="."||name==".."||name.contains('/'))return false;
  target=data.value(name).toString();if(target.isEmpty())return false;
  const QString server=QDir::homePath()+"/Homeserver/";
  if(target.startsWith(server))return false;
  const QFileInfo link(cache+"Recents/"+name);
  return link.isSymLink() && link.symLinkTarget()==target && QFileInfo(target).isFile();
 }
 KIO::UDSEntry item(const QString&name,const QString&target){
  const QFileInfo file(target);struct stat st{};auto link=(cache+"Recents/"+name).toLocal8Bit();lstat(link.constData(),&st);
  KIO::UDSEntry e;e.fastInsert(KIO::UDSEntry::UDS_NAME,name);e.fastInsert(KIO::UDSEntry::UDS_DISPLAY_NAME,name);
  e.fastInsert(KIO::UDSEntry::UDS_FILE_TYPE,S_IFREG);e.fastInsert(KIO::UDSEntry::UDS_ACCESS,0444);
  e.fastInsert(KIO::UDSEntry::UDS_SIZE,file.size());e.fastInsert(KIO::UDSEntry::UDS_MODIFICATION_TIME,file.lastModified().toSecsSinceEpoch());
  e.fastInsert(KIO::UDSEntry::UDS_ACCESS_TIME,st.st_mtime);
  e.fastInsert(KIO::UDSEntry::UDS_LOCAL_PATH,target);e.fastInsert(KIO::UDSEntry::UDS_TARGET_URL,QUrl::fromLocalFile(target).toString());
  e.fastInsert(KIO::UDSEntry::UDS_MIME_TYPE,QMimeDatabase().mimeTypeForFile(file,QMimeDatabase::MatchExtension).name());return e;
 }
 KIO::UDSEntry root(){KIO::UDSEntry e;e.fastInsert(KIO::UDSEntry::UDS_NAME,".");e.fastInsert(KIO::UDSEntry::UDS_DISPLAY_NAME,"Recents");e.fastInsert(KIO::UDSEntry::UDS_FILE_TYPE,S_IFDIR);e.fastInsert(KIO::UDSEntry::UDS_ACCESS,0555);e.fastInsert(KIO::UDSEntry::UDS_MIME_TYPE,"inode/directory");return e;}
public:
 FilesRecent(const QByteArray&pool,const QByteArray&app):WorkerBase("filesrecent",pool,app){}
 KIO::WorkerResult listDir(const QUrl&url)override{
  if(!url.path().isEmpty()&&url.path()!="/")return KIO::WorkerResult::fail(KIO::ERR_DOES_NOT_EXIST,url.toDisplayString());
  listEntry(root());const auto data=entries();for(auto i=data.begin();i!=data.end();++i){QString target;if(resolve(i.key(),data,target))listEntry(item(i.key(),target));}
  return KIO::WorkerResult::pass();
 }
 KIO::WorkerResult stat(const QUrl&url)override{
  if(url.path().isEmpty()||url.path()=="/"){statEntry(root());return KIO::WorkerResult::pass();}
  QString target;const auto name=url.path().mid(1);if(!resolve(name,entries(),target))return KIO::WorkerResult::fail(KIO::ERR_DOES_NOT_EXIST,url.toDisplayString());
  statEntry(item(name,target));return KIO::WorkerResult::pass();
 }
 KIO::WorkerResult get(const QUrl&url)override{
  QString target;if(!resolve(url.path().mid(1),entries(),target))return KIO::WorkerResult::fail(KIO::ERR_DOES_NOT_EXIST,url.toDisplayString());
  redirection(QUrl::fromLocalFile(target));return KIO::WorkerResult::pass();
 }
};
class Metadata : public QObject {
 Q_OBJECT
 Q_PLUGIN_METADATA(IID "org.kde.kio.worker.filesrecent" FILE "filesrecent.json")
};
extern "C" int Q_DECL_EXPORT kdemain(int argc,char**argv){QCoreApplication app(argc,argv);app.setApplicationName("filesrecent");if(argc!=4)return 1;FilesRecent worker(argv[2],argv[3]);worker.dispatchLoop();return 0;}
#include "filesrecent.moc"
