import 'dart:convert';
import 'package:http/http.dart'as http;
import 'package:image_picker/image_picker.dart';


class AnalysisApi {
  //Spring 서버 주소
  static const String baseUrl =
    'http://localhost:8080/rally-mvc/api/analyses';
  //영상 업로드 및 분석 요청
  static Future<Map<String,dynamic>> uploadVideo(
    XFile video,
  ) async{
    //요청 주소 설정
    final uri=Uri.parse(baseUrl);

    //multipart 요청 생성
    final request = http.MultipartRequest('POST', uri);

    //영상 제목 전달
    request.fields['title'] = video.name;

    //영상 파일 첨부
    request.files.add(
      http.MultipartFile(
        'file',
        video.openRead(),
        await video.length(),
        filename:video.name,
      ),
    );
    //서버에 요청 전송
    final response =await request.send();
    //응답 데이터 가져오기
    final body=await response.stream.bytesToString();
    //분석요청 성공
    if(response.statusCode==202){
      return jsonDecode(body);

    }else {
      throw Exception('영상 업로드 실패:${response.statusCode}');
    }
  }

}