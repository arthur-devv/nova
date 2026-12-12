#include <QApplication>
#include <QImage>
#include <QDir>
#include <KIO/ThumbnailCreator>
#include <KPluginFactory>
#include <KPluginMetaData>
#include <KIO/ListJob>
#include <KIO/UDSEntry>
#include <cstdio>
int main(int argc,char**argv){
 QApplication a(argc,argv);
 auto loaded=KPluginFactory::instantiatePlugin<KIO::ThumbnailCreator>(KPluginMetaData(QString::fromLocal8Bit(argv[1])),nullptr);
 if(!loaded){fprintf(stderr,"Plugin load failed\n");return 1;}
 for(int i=2;i<argc;i++){
  QString path=QString::fromLocal8Bit(argv[i]);QString mime=path.endsWith("pdf")?"application/pdf":"video/mp4";
  KIO::ThumbnailRequest r(QUrl::fromLocalFile(path),QSize(512,512),mime,1,0);
  auto result=loaded.plugin->create(r);
  printf("%s valid=%d size=%dx%d\n",argv[i],result.isValid(),result.image().width(),result.image().height());
  if(!result.isValid())return 2;
  result.image().save(path+".preview.png");
 }
 auto *job=KIO::listDir(QUrl::fromLocalFile(QDir::homePath()+"/.cache/files/Recents"),KIO::HideProgressInfo);
 QObject::connect(job,&KIO::ListJob::entries,[](KIO::Job*,const KIO::UDSEntryList &items){
  int count=0;for(const auto&e:items){if(count++<4)printf("recent: %s mtime=%lld link=%d\n",qPrintable(e.stringValue(KIO::UDSEntry::UDS_NAME)),e.numberValue(KIO::UDSEntry::UDS_MODIFICATION_TIME),e.contains(KIO::UDSEntry::UDS_LINK_DEST));}
 });
 job->exec();delete loaded.plugin;return 0;
}
