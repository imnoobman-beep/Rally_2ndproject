package com.rally.analysis.service;

import java.util.List;
import java.util.Map;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;
import org.springframework.web.server.ResponseStatusException;

import com.fasterxml.jackson.databind.JsonNode;
import com.rally.analysis.dao.AnalysisDao;
import com.rally.analysis.dto.AnalysisDto;

@Service
public class AnalysisService {
	private final AnalysisDao dao;
	
	//AI 서버 주소
	private final String aiServerUrl = "http://127.0.0.1:8000";
	
	//http통신 객체
	private final RestTemplate restTemplate;
	
	@Autowired
	public AnalysisService(AnalysisDao dao) {
		this.dao = dao;
		
		SimpleClientHttpRequestFactory factory = 
				new SimpleClientHttpRequestFactory();
		
		factory.setConnectTimeout(3000);
		factory.setReadTimeout(5000);
		
		restTemplate = new RestTemplate(factory);
	}
	//영상 목록 조회
	public List<AnalysisDto>list(){
		return dao.findAll();
		}
	
	//영상 정보 등록
	public int write(AnalysisDto dto) {
		String title =dto.getTitle();
		String originalName =dto.getOriginalName();
		String videoPath=dto.getVideoPath();
		
		return dao.write(title, originalName, videoPath);
	}
	//AI서버 연결상태 확인
	public JsonNode health() {
		try {
			return restTemplate.getForObject(aiServerUrl+"/health", JsonNode.class);
		}catch(RestClientException e) {
			throw new ResponseStatusException(
				HttpStatus.BAD_GATEWAY,"AI 서버 연결 실패",e);
			}
		}
	//AI영상 분석 요청
	public JsonNode startAnalysis(String videoId) {
		Map<String,String>request = Map.of("video_id",videoId);
		
		try {
			JsonNode result =restTemplate.postForObject(
					aiServerUrl+"/analyze",
					request,JsonNode.class);
			if(result ==null) {
				throw new ResponseStatusException(
						HttpStatus.BAD_GATEWAY,
						"AI서버 응답이 없습니다.");
			}
			return result;
		}catch(RestClientException e) {
			throw new ResponseStatusException(
					HttpStatus.BAD_GATEWAY,
					"AI 분석 요청 실패",e);
		}
		
	}
}
